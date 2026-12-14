use std::sync::Arc;

use objc2::MainThreadMarker;
use objc2_app_kit::{NSApplication, NSWindow};
use tauri::menu::{MenuItem, Submenu};
use tauri::{App, AppHandle, Manager};

use crate::native_menu::{append_submenu, prefers_german, text};
use crate::{family_broker, is_local_renderer, launch_owner, MAIN_WINDOW};
use family_broker::{Gate, Outcome, PRODUCTS};

pub(crate) fn install(app: &App) -> tauri::Result<()> {
    let Some(home) = launch_owner::family_home() else {
        return Ok(());
    };
    let german = prefers_german();
    let submenu = Submenu::new(app, text(german, "Familie", "Family"), true)?;
    let status = MenuItem::new(app, text(german, "Bereit", "Ready"), false, None::<&str>)?;
    let choices = PRODUCTS
        .iter()
        .map(|product| {
            MenuItem::with_id(
                app,
                format!("authority-family-{}", product.id),
                product.title,
                true,
                None::<&str>,
            )
        })
        .collect::<tauri::Result<Vec<_>>>()?;
    for item in &choices {
        submenu.append(item)?;
    }
    submenu.append(&status)?;
    append_submenu(app, &submenu)?;

    let gate = Arc::new(Gate::default());
    app.on_menu_event(move |app, event| {
        let Some((index, _)) = choices
            .iter()
            .enumerate()
            .find(|(_, item)| item.id() == event.id())
        else {
            return;
        };
        if !has_unobstructed_window(app) || !launch_owner::is_live_family_caller(&home) {
            let _ = status.set_text(outcome_text(german, Outcome::Unavailable));
            return;
        }
        if let Err(outcome) = gate.begin() {
            let _ = status.set_text(outcome_text(german, outcome));
            return;
        }
        let _ = status.set_text(outcome_text(german, Outcome::Busy));
        set_choices(&choices, false);

        let target = PRODUCTS[index];
        let app = app.clone();
        let home = home.clone();
        let status = status.clone();
        let choices = choices.clone();
        let gate = gate.clone();
        tauri::async_runtime::spawn(async move {
            let outcome =
                tauri::async_runtime::spawn_blocking(move || family_broker::run(&home, target))
                    .await
                    .unwrap_or(Outcome::Uncertain);
            let _ = app.run_on_main_thread(move || {
                gate.finish(outcome);
                let _ = status.set_text(outcome_text(german, outcome));
                set_choices(&choices, outcome != Outcome::Uncertain);
            });
        });
    });
    Ok(())
}

fn has_unobstructed_window(app: &AppHandle) -> bool {
    let (Some(window), Some(main_thread)) =
        (app.get_webview_window(MAIN_WINDOW), MainThreadMarker::new())
    else {
        return false;
    };
    if !window.url().is_ok_and(|url| is_local_renderer(&url)) {
        return false;
    }
    let Ok(pointer) = window.ns_window() else {
        return false;
    };
    // The Tauri window owns this pointer. Borrow the AppKit window on the main thread only.
    let Some(native) = (unsafe { pointer.cast::<NSWindow>().as_ref() }) else {
        return false;
    };
    native.isVisible()
        && native.attachedSheet().is_none()
        && NSApplication::sharedApplication(main_thread)
            .modalWindow()
            .is_none()
}

fn set_choices(choices: &[MenuItem<tauri::Wry>], enabled: bool) {
    for choice in choices {
        let _ = choice.set_enabled(enabled);
    }
}

fn outcome_text(german: bool, outcome: Outcome) -> &'static str {
    match outcome {
        Outcome::Focused => text(
            german,
            "Fensterwechsel bestätigt",
            "Window switch confirmed",
        ),
        Outcome::Rejected => text(german, "Fensterwechsel abgelehnt", "Window switch declined"),
        Outcome::Unavailable => text(
            german,
            "Wechsel momentan nicht verfügbar",
            "Switch unavailable",
        ),
        Outcome::Busy => text(german, "Fensterwechsel läuft", "Switch in progress"),
        Outcome::Uncertain => text(
            german,
            "Ausgang des Wechsels unklar",
            "Switch outcome unknown",
        ),
    }
}
