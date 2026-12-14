use std::sync::OnceLock;

use tauri::menu::{MenuItem, Submenu};
use tauri::{App, Manager};

use crate::native_menu::{append_submenu, prefers_german, text};
use crate::native_writer_projection::writer_graph_delivery;
use crate::{is_local_renderer, launch_owner, MAIN_WINDOW};

const WRITER_GRAPH_LIMIT: usize = 4 * 1024 * 1024;
static PRODUCT_HOST: OnceLock<tauri::AppHandle> = OnceLock::new();

extern "C" {
    fn authority_open_product_test_host() -> i32;
    fn authority_bind_product_writer_graph(receiver: extern "C" fn(*const u8, usize)) -> i32;
}

extern "C" fn receive_writer_graph(bytes: *const u8, length: usize) {
    if bytes.is_null() || !(1..=WRITER_GRAPH_LIMIT).contains(&length) {
        return;
    }
    let Some(app) = PRODUCT_HOST.get() else {
        return;
    };
    // Swift owns this buffer for the duration of this call. Serialization copies
    // it before dispatch to the native application's main thread.
    let bytes = unsafe { std::slice::from_raw_parts(bytes, length) };
    let Some(script) = writer_graph_delivery(bytes) else {
        return;
    };
    let handle = app.clone();
    let _ = app.run_on_main_thread(move || {
        let Some(window) = handle.get_webview_window(MAIN_WINDOW) else {
            return;
        };
        if window.url().is_ok_and(|url| is_local_renderer(&url)) {
            let _ = window.eval(script);
        }
    });
}

pub(crate) fn install(app: &App) -> tauri::Result<()> {
    let Some(home) = launch_owner::family_home() else {
        return Ok(());
    };
    if PRODUCT_HOST.set(app.handle().clone()).is_err()
        || unsafe { authority_bind_product_writer_graph(receive_writer_graph) } != 1
    {
        return Ok(());
    }
    let german = prefers_german();
    let menu = Submenu::new(app, text(german, "Testhost", "Test Host"), true)?;
    let open = MenuItem::with_id(
        app,
        "authority-product-testhost-open",
        text(german, "Testhost öffnen", "Open Test Host"),
        true,
        None::<&str>,
    )?;
    let status = MenuItem::new(app, text(german, "Bereit", "Ready"), false, None::<&str>)?;
    menu.append(&open)?;
    menu.append(&status)?;
    append_submenu(app, &menu)?;

    app.on_menu_event(move |app, event| {
        if event.id() != open.id() {
            return;
        }
        let app_handle = app.clone();
        let home = home.clone();
        let status = status.clone();
        let _ = app.run_on_main_thread(move || {
            let ready_window = app_handle
                .get_webview_window(MAIN_WINDOW)
                .is_some_and(|window| {
                    window.is_visible().unwrap_or(false)
                        && window.url().is_ok_and(|url| is_local_renderer(&url))
                });
            let opened = ready_window
                && launch_owner::is_live_family_caller(&home)
                // The Swift entry checks the same process, signed product and packaged assets.
                && unsafe { authority_open_product_test_host() } == 1;
            let message = if opened {
                text(german, "Bereit", "Ready")
            } else {
                text(german, "Momentan nicht verfügbar", "Currently unavailable")
            };
            let _ = status.set_text(message);
        });
    });
    Ok(())
}
