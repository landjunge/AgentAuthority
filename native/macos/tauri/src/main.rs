mod child_processes;
mod family_broker;
#[cfg(feature = "local-product-testhost")]
mod family_magnet;
mod family_menu;
mod folder_engine;
mod launch_owner;
mod legacy_showbox;
mod local_folder;
mod local_projection;
mod native_menu;
#[cfg(feature = "local-product-testhost")]
mod native_writer_projection;
#[path = "../package_policy.rs"]
mod package_policy;
#[cfg(feature = "local-product-testhost")]
mod product_test_host_menu;
#[cfg(not(feature = "local-product-testhost"))]
mod stage_access_status;

use objc2_foundation::NSBundle;
use serde_json::Value;
use tauri::ipc::{InvokeBody, Request};
use tauri::{
    AppHandle, Manager, RunEvent, State, Url, WebviewUrl, WebviewWindow, WebviewWindowBuilder,
};

use child_processes::ChildProcesses;

const MAIN_WINDOW: &str = "authority-main";

fn is_local_renderer(url: &Url) -> bool {
    url.scheme() == "tauri"
        && url.host_str() == Some("localhost")
        && url.port().is_none()
        && url.username().is_empty()
        && url.password().is_none()
        && matches!(url.path(), "" | "/" | "/index.html")
        && url.query().is_none()
}

fn reopen_main_window(app: &AppHandle) -> tauri::Result<()> {
    let Some(window) = app.get_webview_window(MAIN_WINDOW) else {
        return Ok(());
    };
    app.show()?;
    window.unminimize()?;
    window.show()?;
    window.set_focus()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn renderer_location_uses_the_bundled_macos_origin() {
        for location in [
            "tauri://localhost",
            "tauri://localhost/",
            "tauri://localhost/index.html#graph",
        ] {
            assert!(is_local_renderer(&Url::parse(location).unwrap()));
        }
        for location in [
            "https://localhost/",
            "tauri://localhost:9000/",
            "tauri://other/index.html",
            "tauri://user@localhost/",
            "tauri://localhost/?report=1",
            "tauri://localhost/another-page",
        ] {
            assert!(!is_local_renderer(&Url::parse(location).unwrap()));
        }
    }
}

#[tauri::command]
async fn project_local_report(
    window: WebviewWindow,
    request: Request<'_>,
    processes: State<'_, ChildProcesses>,
) -> Result<Value, String> {
    if window.label() != MAIN_WINDOW || !window.url().is_ok_and(|url| is_local_renderer(&url)) {
        return Err("Local report projection is unavailable in this window".into());
    }
    let InvokeBody::Raw(report) = request.body() else {
        return Err("Expected report bytes".into());
    };
    if report.is_empty() || report.len() > local_projection::MAX_REPORT_BYTES {
        return Err("Unable to read the selected report".into());
    }
    let report = report.clone();
    let helper = std::env::current_exe()
        .map_err(|_| "Local report process is unavailable")?
        .with_file_name("AuthorityLocalProjection");
    let processes = processes.inner().clone();
    tauri::async_runtime::spawn_blocking(move || {
        let response = local_projection::project_report(&processes, &helper, &report)
            .map_err(|_| "Unable to read the selected report")?;
        serde_json::from_slice(&response).map_err(|_| "Invalid report projection")
    })
    .await
    .map_err(|_| "Local report process is unavailable")?
    .map_err(str::to_owned)
}

fn main() {
    let context = tauri::generate_context!();
    let config = context.config();
    let bundle = NSBundle::mainBundle();
    let native_identifier = bundle.bundleIdentifier().map(|value| value.to_string());
    let is_app_bundle = bundle
        .bundleURL()
        .pathExtension()
        .is_some_and(|value| value.to_string() == "app");
    let identity = package_policy::HostRole::for_configuration(
        cfg!(feature = "local-product-testhost"),
        &config.identifier,
        config.product_name.as_deref(),
        config.main_binary_name.as_deref(),
        config.bundle.active,
    )
    .and_then(|role| {
        role.check_runtime(
            &config.identifier,
            native_identifier.as_deref(),
            is_app_bundle,
        )
    });
    if let Err(message) = identity {
        eprintln!("{message}");
        std::process::exit(78);
    }

    #[cfg(feature = "local-product-testhost")]
    match launch_owner::admit_product_start() {
        Ok(false) => {}
        Ok(true) => return,
        Err(message) => {
            eprintln!("{message}");
            std::process::exit(78);
        }
    }

    tauri::Builder::default()
        .manage(ChildProcesses::default())
        .manage(local_folder::FolderState::default())
        .invoke_handler(tauri::generate_handler![
            project_local_report,
            local_folder::pick_local_source,
            local_folder::refresh_local_source,
            local_folder::cancel_local_source,
            legacy_showbox::read_legacy_showbox,
        ])
        .setup(move |app| {
            #[cfg(not(feature = "local-product-testhost"))]
            if launch_owner::activate_existing_owner() {
                app.handle().exit(0);
                return Ok(());
            }
            let builder =
                WebviewWindowBuilder::new(app, MAIN_WINDOW, WebviewUrl::App("index.html".into()))
                    .title("Agent Authority")
                    .inner_size(1440.0, 900.0)
                    .on_navigation(is_local_renderer);
            #[cfg(not(feature = "local-product-testhost"))]
            builder.min_inner_size(820.0, 620.0).build()?;
            #[cfg(feature = "local-product-testhost")]
            {
                // Assemble the native title bar and join before the first visible frame.
                let window = builder.visible(false).build()?;
                family_magnet::install(&window)?;
                window.show()?;
                window.set_focus()?;
            }
            if family_menu::install(app).is_err() {
                eprintln!("Agent Authority family menu is unavailable");
            }
            #[cfg(feature = "local-product-testhost")]
            if product_test_host_menu::install(app).is_err() {
                eprintln!("Agent Authority Product Test Host menu is unavailable");
            }
            #[cfg(not(feature = "local-product-testhost"))]
            if stage_access_status::install(app, native_identifier.as_deref()).is_err() {
                eprintln!("Agent Authority Stage system status menu is unavailable");
            }
            Ok(())
        })
        .build(context)
        .expect("build Agent Authority desktop")
        .run(|app, event| match event {
            RunEvent::Reopen { .. } => {
                if let Err(error) = reopen_main_window(app) {
                    eprintln!("Unable to reopen Agent Authority: {error}");
                }
            }
            RunEvent::Exit => app.state::<ChildProcesses>().shutdown(),
            _ => {}
        });
}
