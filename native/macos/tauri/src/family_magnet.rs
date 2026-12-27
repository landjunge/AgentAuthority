use objc2::MainThreadMarker;
use std::ffi::c_void;
use tauri::WebviewWindow;

use crate::{launch_owner, MAIN_WINDOW};

extern "C" {
    fn authority_install_window_magnet(window: *mut c_void) -> i32;
}

// Called synchronously after product admission, only for the main window we just created.
// No IPC, renderer-supplied pointer or lookup by window title.
pub(crate) fn install(window: &WebviewWindow) -> Result<(), Box<dyn std::error::Error>> {
    if window.label() != MAIN_WINDOW
        || MainThreadMarker::new().is_none()
        || launch_owner::family_home().is_none()
    {
        return Err("Invalid Agent Authority magnet owner".into());
    }
    let native = window.ns_window()?;
    // SAFETY: Tauri owns this live NSWindow throughout the synchronous main-thread call.
    if native.is_null() || unsafe { authority_install_window_magnet(native) } != 1 {
        return Err("Could not attach the native Agent Authority magnet".into());
    }
    Ok(())
}
