use objc2_foundation::NSLocale;
use tauri::menu::{Menu, Submenu};
use tauri::{App, Wry};

pub(crate) fn append_submenu(app: &App, submenu: &Submenu<Wry>) -> tauri::Result<()> {
    if let Some(menu) = app.menu() {
        menu.append(submenu)?;
    } else {
        let menu = Menu::default(app.handle())?;
        menu.append(submenu)?;
        app.set_menu(menu)?;
    }
    Ok(())
}

pub(crate) fn prefers_german() -> bool {
    let languages = NSLocale::preferredLanguages();
    (0..languages.count())
        .find_map(|index| {
            let preference = languages.objectAtIndex(index).to_string();
            match preference.split(['-', '_']).next()? {
                "de" => Some(true),
                "en" => Some(false),
                _ => None,
            }
        })
        .unwrap_or(true)
}

pub(crate) fn text(german: bool, de: &'static str, en: &'static str) -> &'static str {
    if german {
        de
    } else {
        en
    }
}
