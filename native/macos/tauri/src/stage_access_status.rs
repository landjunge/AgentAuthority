use tauri::menu::{MenuItem, Submenu};
use tauri::{App, Manager};

use crate::native_menu::{append_submenu, prefers_german, text};
use crate::MAIN_WINDOW;

const STAGE_ID: &str = "de.agentauthority.tauri-stage";
const CHECKED: u32 = 1 << 2;
const ACCESSIBILITY: u32 = 1 << 0;
const SCREEN_CAPTURE: u32 = 1 << 1;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum PermissionStatus {
    Unchecked,
    NotGranted,
    Granted,
}

fn is_exact_stage(configured: &str, packaged: Option<&str>) -> bool {
    configured == STAGE_ID && packaged == Some(STAGE_ID)
}

fn decode(value: u32) -> (PermissionStatus, PermissionStatus) {
    let allowed = CHECKED | ACCESSIBILITY | SCREEN_CAPTURE;
    if value & CHECKED == 0 || value & !allowed != 0 {
        return (PermissionStatus::Unchecked, PermissionStatus::Unchecked);
    }
    let status = |flag| {
        if value & flag != 0 {
            PermissionStatus::Granted
        } else {
            PermissionStatus::NotGranted
        }
    };
    (status(ACCESSIBILITY), status(SCREEN_CAPTURE))
}

extern "C" {
    fn authority_stage_access_status() -> u32;
}

pub(crate) fn install(app: &App, packaged_identifier: Option<&str>) -> tauri::Result<()> {
    if !is_exact_stage(&app.config().identifier, packaged_identifier) {
        return Ok(());
    }
    let german = prefers_german();
    let submenu = Submenu::new(
        app,
        text(german, "Systemstatus (Stage)", "System status (Stage)"),
        true,
    )?;
    let refresh = MenuItem::with_id(
        app,
        "authority-stage-access-status-refresh",
        text(german, "Status prüfen", "Check status"),
        true,
        None::<&str>,
    )?;
    let ax = text(german, "Bedienungshilfen", "Accessibility");
    let screen = text(german, "Bildschirmaufnahme", "Screen recording");
    let accessibility = MenuItem::new(
        app,
        status_label(german, ax, PermissionStatus::Unchecked),
        false,
        None::<&str>,
    )?;
    let screen_capture = MenuItem::new(
        app,
        status_label(german, screen, PermissionStatus::Unchecked),
        false,
        None::<&str>,
    )?;
    submenu.append(&accessibility)?;
    submenu.append(&screen_capture)?;
    submenu.append(&refresh)?;
    append_submenu(app, &submenu)?;

    app.on_menu_event(move |app, event| {
        if event.id() != refresh.id() || app.get_webview_window(MAIN_WINDOW).is_none() {
            return;
        }
        // The native ABI has no inputs and checks its own bundle identifier before preflight.
        let (ax_status, screen_status) = decode(unsafe { authority_stage_access_status() });
        let _ = accessibility.set_text(status_label(german, ax, ax_status));
        let _ = screen_capture.set_text(status_label(german, screen, screen_status));
    });
    Ok(())
}

fn status_label(german: bool, category: &str, status: PermissionStatus) -> String {
    let label = match status {
        PermissionStatus::Unchecked => text(german, "Nicht geprüft", "Unchecked"),
        PermissionStatus::NotGranted => text(german, "Nicht freigegeben", "Not granted"),
        PermissionStatus::Granted => text(german, "Freigegeben", "Granted"),
    };
    format!("{category} · {label}")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_native_menu_requires_the_exact_packaged_stage() {
        assert!(is_exact_stage(STAGE_ID, Some(STAGE_ID)));
        for role in [
            None,
            Some("de.agentauthority.observer"),
            Some("de.agentauthority.tauri-review"),
        ] {
            assert!(!is_exact_stage(STAGE_ID, role));
        }
        assert!(!is_exact_stage(
            "de.agentauthority.tauri-review",
            Some(STAGE_ID)
        ));
    }

    #[test]
    fn absent_or_invalid_preflight_is_unchecked_not_denied() {
        use PermissionStatus::*;
        for value in [0, ACCESSIBILITY, SCREEN_CAPTURE, CHECKED | 8] {
            assert_eq!(decode(value), (Unchecked, Unchecked));
        }
        assert_eq!(decode(CHECKED), (NotGranted, NotGranted));
        assert_eq!(decode(CHECKED | ACCESSIBILITY), (Granted, NotGranted));
        assert_eq!(decode(CHECKED | SCREEN_CAPTURE), (NotGranted, Granted));
        assert_eq!(
            decode(CHECKED | ACCESSIBILITY | SCREEN_CAPTURE),
            (Granted, Granted)
        );
    }
}
