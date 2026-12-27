use std::ffi::{CStr, OsString};
use std::io;
use std::os::unix::ffi::OsStringExt;
use std::path::PathBuf;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

use block2::RcBlock;
use objc2::MainThreadMarker;
use objc2_app_kit::{NSModalResponseCancel, NSModalResponseOK, NSOpenPanel, NSWindow};
use objc2_foundation::{NSLocale, NSString, NSURL};
use serde_json::Value;
use tauri::{Manager, State, WebviewWindow};

use crate::{folder_engine, is_local_renderer, local_projection, ChildProcesses, MAIN_WINDOW};

type SourceResult<T> = Result<T, &'static str>;
const FAILED: &str = "source.failed";
const INVALID: &str = "source.invalid";
const NO_RUNTIME: &str = "source.noRuntime";
const SOURCE_TIMEOUT: Duration = Duration::from_secs(30);

#[derive(Clone)]
struct Source {
    folder: PathBuf,
    id: String,
}

struct Active {
    cancelled: Arc<AtomicBool>,
    scanning: bool,
}

#[derive(Default)]
struct Registry {
    selected: Option<Source>,
    active: Option<Active>,
}

#[derive(Default)]
pub(crate) struct FolderState(Arc<Mutex<Registry>>);

struct Job {
    owner: Arc<Mutex<Registry>>,
    cancelled: Arc<AtomicBool>,
}

impl FolderState {
    fn begin(&self) -> SourceResult<Job> {
        let mut registry = self.0.lock().map_err(|_| FAILED)?;
        if registry.active.is_some() {
            return Err(FAILED);
        }
        let cancelled = Arc::new(AtomicBool::new(false));
        registry.active = Some(Active {
            cancelled: Arc::clone(&cancelled),
            scanning: false,
        });
        Ok(Job {
            owner: Arc::clone(&self.0),
            cancelled,
        })
    }
}

impl Job {
    fn selected(&self) -> SourceResult<Source> {
        self.owner
            .lock()
            .map_err(|_| FAILED)?
            .selected
            .clone()
            .ok_or(INVALID)
    }

    fn start_scan(&self) -> SourceResult<()> {
        let mut registry = self.owner.lock().map_err(|_| FAILED)?;
        let active = registry.active.as_mut().ok_or(FAILED)?;
        active.scanning = true;
        Ok(())
    }

    fn publish_selection(&self, source: Source) -> SourceResult<()> {
        let mut registry = self.owner.lock().map_err(|_| FAILED)?;
        if self.cancelled.load(Ordering::Acquire) {
            return Err("source.cancelled");
        }
        registry.active.as_mut().ok_or(FAILED)?.scanning = false;
        registry.selected = Some(source);
        Ok(())
    }
}

impl Drop for Job {
    fn drop(&mut self) {
        if let Ok(mut registry) = self.owner.lock() {
            registry.active = None;
        }
    }
}

fn verify_workspace(window: &WebviewWindow) -> SourceResult<()> {
    if window.label() == MAIN_WINDOW && window.url().is_ok_and(|url| is_local_renderer(&url)) {
        Ok(())
    } else {
        Err(FAILED)
    }
}

#[tauri::command]
pub(crate) async fn pick_local_source(
    window: WebviewWindow,
    state: State<'_, FolderState>,
    source_id: String,
) -> SourceResult<Option<Value>> {
    verify_workspace(&window)?;
    if !folder_engine::valid_source_id(&source_id) {
        return Err(INVALID);
    }
    let job = state.begin()?;
    let Some(folder) = choose_folder(&window).await? else {
        return Ok(None);
    };
    verify_workspace(&window)?;
    scan(
        &window,
        job,
        Source {
            folder,
            id: source_id,
        },
    )
    .await
    .map(Some)
}

#[tauri::command]
pub(crate) async fn refresh_local_source(
    window: WebviewWindow,
    state: State<'_, FolderState>,
) -> SourceResult<Value> {
    verify_workspace(&window)?;
    let job = state.begin()?;
    let selected = job.selected()?;
    scan(&window, job, selected).await
}

#[tauri::command]
pub(crate) fn cancel_local_source(
    window: WebviewWindow,
    state: State<'_, FolderState>,
) -> SourceResult<bool> {
    verify_workspace(&window)?;
    let registry = state.inner().0.lock().map_err(|_| FAILED)?;
    Ok(registry
        .active
        .as_ref()
        .is_some_and(|active| active.scanning && !active.cancelled.swap(true, Ordering::AcqRel)))
}

async fn choose_folder(window: &WebviewWindow) -> SourceResult<Option<PathBuf>> {
    let (result, mut receive) = tauri::async_runtime::channel(1);
    let selected_window = window.clone();
    window
        .run_on_main_thread(move || {
            if let Err(error) = show_folder_sheet(&selected_window, result.clone()) {
                let _ = result.try_send(Err(error));
            }
        })
        .map_err(|_| FAILED)?;
    receive.recv().await.ok_or(FAILED)?
}

fn show_folder_sheet(
    window: &WebviewWindow,
    result: tauri::async_runtime::Sender<SourceResult<Option<PathBuf>>>,
) -> SourceResult<()> {
    verify_workspace(window)?;
    let main_thread = MainThreadMarker::new().ok_or(FAILED)?;
    let pointer = window.ns_window().map_err(|_| FAILED)?;
    // Tauri owns this live window. The pointer is borrowed only on the main thread.
    let native_window = unsafe { pointer.cast::<NSWindow>().as_ref() }.ok_or(FAILED)?;
    let panel = NSOpenPanel::openPanel(main_thread);
    // Only suggest a location. The sheet still requires explicit selection.
    if let Ok(documents) = window.path().document_dir() {
        let work = documents.join("KiraBridge Family/Agent Authority");
        if work.symlink_metadata().is_ok_and(|meta| meta.is_dir()) {
            if let Some(path) = work.to_str() {
                let url = NSURL::fileURLWithPath_isDirectory(&NSString::from_str(path), true);
                panel.setDirectoryURL(Some(&url));
            }
        }
    }
    panel.setCanChooseDirectories(true);
    panel.setCanChooseFiles(false);
    panel.setAllowsMultipleSelection(false);
    panel.setResolvesAliases(false);
    let (title, prompt) = picker_text()?;
    panel.setTitle(Some(&title));
    panel.setPrompt(Some(&prompt));
    let selected_panel = panel.clone();
    let callback = RcBlock::new(move |response| {
        let selection = if response == NSModalResponseOK {
            selected_panel
                .URL()
                .filter(|url| url.isFileURL())
                .map(|url| {
                    // Copy the native filesystem bytes while the selected NSURL is still alive.
                    let raw_path =
                        unsafe { CStr::from_ptr(url.fileSystemRepresentation().as_ptr()) };
                    Some(PathBuf::from(OsString::from_vec(
                        raw_path.to_bytes().to_vec(),
                    )))
                })
                .ok_or(INVALID)
        } else if response == NSModalResponseCancel {
            Ok(None)
        } else {
            Err(FAILED)
        };
        let _ = result.try_send(selection);
    });
    panel.beginSheetModalForWindow_completionHandler(native_window, &callback);
    Ok(())
}

fn picker_text() -> SourceResult<(objc2::rc::Retained<NSString>, objc2::rc::Retained<NSString>)> {
    let languages = NSLocale::preferredLanguages();
    let language = (0..languages.count())
        .find_map(|index| {
            let preference = languages.objectAtIndex(index).to_string();
            match preference.split(['-', '_']).next()? {
                "de" => Some("de"),
                "en" => Some("en"),
                _ => None,
            }
        })
        .unwrap_or("de");
    let catalog: Value = serde_json::from_str(include_str!(
        "../../Sources/AuthorityCore/Resources/Strings.json"
    ))
    .map_err(|_| FAILED)?;
    let text = |key: &str| {
        catalog[key][language]
            .as_str()
            .map(NSString::from_str)
            .ok_or(FAILED)
    };
    Ok((text("source.title")?, text("source.confirm")?))
}

async fn scan(window: &WebviewWindow, job: Job, source: Source) -> SourceResult<Value> {
    let resources = window.path().resource_dir().map_err(|_| NO_RUNTIME)?;
    let python = resources.join("Runtime/bin/python3.12");
    let engine = resources.join("Engine");
    let helper = std::env::current_exe()
        .map_err(|_| FAILED)?
        .with_file_name("AuthorityLocalProjection");
    let processes = window.state::<ChildProcesses>().inner().clone();
    job.start_scan()?;
    tauri::async_runtime::spawn_blocking(move || {
        if !python.is_file() || !engine.join("agent_authority/__init__.py").is_file() {
            return Err(NO_RUNTIME);
        }
        let deadline = Instant::now() + SOURCE_TIMEOUT;
        let report = folder_engine::inspect(
            &processes,
            &python,
            &engine,
            &source.folder,
            &source.id,
            deadline,
            &job.cancelled,
        )
        .map_err(source_error)?;
        let projected = local_projection::project_report_before(
            &processes,
            &helper,
            &report,
            deadline,
            Some(&job.cancelled),
        )
        .map_err(source_error)?;
        let value: Value = serde_json::from_slice(&projected).map_err(|_| INVALID)?;
        if value["schema"] != "agent-authority-local-projection-v1" || value["reportSource"] != true
        {
            return Err(INVALID);
        }
        job.publish_selection(source)?;
        Ok(value)
    })
    .await
    .map_err(|_| FAILED)?
}

fn source_error(error: io::Error) -> &'static str {
    match error.kind() {
        io::ErrorKind::Interrupted => "source.cancelled",
        io::ErrorKind::TimedOut | io::ErrorKind::FileTooLarge => "source.timeout",
        io::ErrorKind::InvalidInput | io::ErrorKind::InvalidData => INVALID,
        _ => FAILED,
    }
}
