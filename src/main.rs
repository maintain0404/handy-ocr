#![cfg_attr(not(target_os = "macos"), allow(dead_code))]

#[cfg(not(target_os = "macos"))]
compile_error!("Handy OCR supports macOS only.");

use std::{
    env, fs,
    io::Write,
    path::PathBuf,
    process::{Command, Stdio},
    sync::{
        Arc,
        atomic::{AtomicBool, Ordering},
    },
    time::{SystemTime, UNIX_EPOCH},
};

use global_hotkey::{
    GlobalHotKeyEvent, GlobalHotKeyManager, HotKeyState,
    hotkey::{HotKey, Modifiers},
};
use tao::{
    event::Event,
    event_loop::{ControlFlow, EventLoopBuilder, EventLoopProxy},
    platform::macos::{ActivationPolicy, EventLoopExtMacOS},
};
use tray_icon::{
    Icon, TrayIconBuilder,
    menu::{Menu, MenuEvent, MenuItem, PredefinedMenuItem},
};

const DEFAULT_SHORTCUT: &str = "cmd+shift+2";
const CAPTURE_MENU_ID: &str = "capture";
const SETTINGS_MENU_ID: &str = "settings";
const QUIT_MENU_ID: &str = "quit";

#[derive(Debug)]
enum UserEvent {
    HotKey(GlobalHotKeyEvent),
    Menu(MenuEvent),
    CaptureFinished(Result<String, String>),
}

fn main() {
    if let Err(error) = run() {
        eprintln!("Handy OCR failed to start: {error}");
        let _ = show_alert(
            "failure",
            "Handy OCR Failed to Start",
            &format!("The app could not be started.\n\n{error}"),
        );
        std::process::exit(1);
    }
}

fn run() -> Result<(), String> {
    let mut event_loop = EventLoopBuilder::<UserEvent>::with_user_event().build();
    event_loop.set_activation_policy(ActivationPolicy::Accessory);
    let proxy = event_loop.create_proxy();

    let saved_shortcut = load_shortcut().unwrap_or_else(|| DEFAULT_SHORTCUT.to_string());
    let mut current_hotkey = parse_shortcut(&saved_shortcut)
        .or_else(|_| parse_shortcut(DEFAULT_SHORTCUT))
        .map_err(|error| format!("Invalid default shortcut: {error}"))?;

    let hotkey_manager = GlobalHotKeyManager::new()
        .map_err(|error| format!("Failed to initialize the shortcut manager: {error}"))?;
    hotkey_manager.register(current_hotkey).map_err(|error| {
        format!(
            "Failed to register {}: {error}",
            display_shortcut(current_hotkey)
        )
    })?;

    let capture_item = MenuItem::with_id(
        CAPTURE_MENU_ID,
        format!("Capture Region ({})", display_shortcut(current_hotkey)),
        true,
        None,
    );
    let settings_item = MenuItem::with_id(SETTINGS_MENU_ID, "Settings…", true, None);
    let separator = PredefinedMenuItem::separator();
    let quit_item = MenuItem::with_id(QUIT_MENU_ID, "Quit Handy OCR", true, None);
    let menu = Menu::with_items(&[&capture_item, &settings_item, &separator, &quit_item])
        .map_err(|error| format!("Failed to create the menu: {error}"))?;

    let _tray_icon = TrayIconBuilder::new()
        .with_menu(Box::new(menu))
        .with_tooltip("Handy OCR")
        .with_icon(status_icon()?)
        .with_icon_as_template(true)
        .build()
        .map_err(|error| format!("Failed to create the menu bar icon: {error}"))?;

    {
        let proxy = proxy.clone();
        GlobalHotKeyEvent::set_event_handler(Some(move |event| {
            let _ = proxy.send_event(UserEvent::HotKey(event));
        }));
    }
    {
        let proxy = proxy.clone();
        MenuEvent::set_event_handler(Some(move |event| {
            let _ = proxy.send_event(UserEvent::Menu(event));
        }));
    }

    let capture_busy = Arc::new(AtomicBool::new(false));

    event_loop.run(move |event, _, control_flow| {
        *control_flow = ControlFlow::Wait;

        match event {
            Event::UserEvent(UserEvent::HotKey(event))
                if event.state == HotKeyState::Pressed && event.id == current_hotkey.id() =>
            {
                begin_capture(proxy.clone(), capture_busy.clone());
            }
            Event::UserEvent(UserEvent::Menu(event)) => match event.id.0.as_str() {
                CAPTURE_MENU_ID => begin_capture(proxy.clone(), capture_busy.clone()),
                SETTINGS_MENU_ID => {
                    match request_shortcut(display_shortcut(current_hotkey).as_str()) {
                        Ok(Some(candidate_text)) => match parse_shortcut(&candidate_text) {
                            Ok(candidate) if candidate == current_hotkey => {}
                            Ok(candidate) => {
                                if let Err(error) = hotkey_manager.unregister(current_hotkey) {
                                    show_alert_best_effort(
                                        "failure",
                                        "Shortcut Change Failed",
                                        &format!(
                                            "The current shortcut could not be unregistered.\n\n{error}"
                                        ),
                                    );
                                    return;
                                }

                                match hotkey_manager.register(candidate) {
                                    Ok(()) => {
                                        current_hotkey = candidate;
                                        capture_item.set_text(format!(
                                            "Capture Region ({})",
                                            display_shortcut(current_hotkey)
                                        ));
                                        if let Err(error) = save_shortcut(&candidate_text) {
                                            show_alert_best_effort(
                                                "failure",
                                                "Settings Could Not Be Saved",
                                                &format!(
                                                    "The shortcut is active for this session, but it could not be saved.\n\n{error}"
                                                ),
                                            );
                                        }
                                    }
                                    Err(error) => {
                                        let _ = hotkey_manager.register(current_hotkey);
                                        show_alert_best_effort(
                                            "failure",
                                            "Shortcut Change Failed",
                                            &format!(
                                                "The shortcut may be in use by another app or the combination may not be supported.\n\n{error}"
                                            ),
                                        );
                                    }
                                }
                            }
                            Err(error) => show_alert_best_effort(
                                "failure",
                                "Invalid Shortcut",
                                &format!(
                                    "Enter a shortcut such as cmd+shift+2.\n\n{error}"
                                ),
                            ),
                        },
                        Ok(None) => {}
                        Err(error) => show_alert_best_effort(
                            "failure",
                            "Settings Could Not Be Opened",
                            &error,
                        ),
                    }
                }
                QUIT_MENU_ID => *control_flow = ControlFlow::Exit,
                _ => {}
            },
            Event::UserEvent(UserEvent::CaptureFinished(result)) => {
                capture_busy.store(false, Ordering::Release);
                match result {
                    Ok(text) => {
                        let preview = preview_text(&text, 600);
                        show_alert_best_effort(
                            "success",
                            "OCR Succeeded",
                            &format!(
                                "The recognized text was copied to the clipboard.\n\n{preview}"
                            ),
                        );
                    }
                    Err(error) => {
                        show_alert_best_effort("failure", "OCR Failed", &error);
                    }
                }
            }
            _ => {}
        }
    });
}

fn begin_capture(proxy: EventLoopProxy<UserEvent>, busy: Arc<AtomicBool>) {
    if busy.swap(true, Ordering::AcqRel) {
        show_alert_best_effort(
            "failure",
            "Capture in Progress",
            "Wait for the current capture and OCR operation to finish.",
        );
        return;
    }

    std::thread::spawn(move || {
        let result = capture_and_copy();
        let _ = proxy.send_event(UserEvent::CaptureFinished(result));
    });
}

fn capture_and_copy() -> Result<String, String> {
    let image_path = temporary_capture_path();
    let result = (|| {
        let status = Command::new("/usr/sbin/screencapture")
            .args(["-i", "-x"])
            .arg(&image_path)
            .status()
            .map_err(|error| format!("Screen capture could not be started.\n\n{error}"))?;

        if !status.success() || !image_path.is_file() {
            return Err("Screen capture was canceled or did not complete.".to_string());
        }

        let metadata = fs::metadata(&image_path)
            .map_err(|error| format!("The captured file could not be read.\n\n{error}"))?;
        if metadata.len() == 0 {
            return Err("The captured image is empty.".to_string());
        }

        let output = Command::new(helper_path())
            .arg("ocr")
            .arg(&image_path)
            .output()
            .map_err(|error| format!("The OCR engine could not be started.\n\n{error}"))?;

        if !output.status.success() {
            let detail = String::from_utf8_lossy(&output.stderr).trim().to_string();
            return Err(if detail.is_empty() {
                "No text could be recognized in the captured region.".to_string()
            } else {
                detail
            });
        }

        let text = normalize_text(&String::from_utf8_lossy(&output.stdout));
        if text.is_empty() {
            return Err("No text was found in the captured region.".to_string());
        }

        copy_to_clipboard(&text)?;
        Ok(text)
    })();

    let _ = fs::remove_file(image_path);
    result
}

fn copy_to_clipboard(text: &str) -> Result<(), String> {
    let mut child = Command::new("/usr/bin/pbcopy")
        .stdin(Stdio::piped())
        .spawn()
        .map_err(|error| format!("The clipboard could not be opened.\n\n{error}"))?;

    child
        .stdin
        .take()
        .ok_or_else(|| "The clipboard input stream could not be opened.".to_string())?
        .write_all(text.as_bytes())
        .map_err(|error| format!("Text could not be written to the clipboard.\n\n{error}"))?;

    let status = child
        .wait()
        .map_err(|error| format!("The clipboard operation did not complete.\n\n{error}"))?;
    if status.success() {
        Ok(())
    } else {
        Err("The clipboard command failed.".to_string())
    }
}

fn parse_shortcut(value: &str) -> Result<HotKey, String> {
    let normalized = normalize_shortcut_input(value);
    let hotkey: HotKey = normalized.parse().map_err(|error| format!("{error}"))?;
    let allowed = Modifiers::SUPER | Modifiers::SHIFT | Modifiers::ALT | Modifiers::CONTROL;
    if hotkey.mods.intersection(allowed).is_empty() {
        return Err("Include at least one of Command, Shift, Option, or Control.".into());
    }
    Ok(hotkey)
}

fn normalize_shortcut_input(value: &str) -> String {
    value
        .trim()
        .replace('⌘', "cmd+")
        .replace('⇧', "shift+")
        .replace('⌥', "option+")
        .replace('⌃', "control+")
        .replace(' ', "")
        .replace("++", "+")
        .trim_matches('+')
        .to_string()
}

fn display_shortcut(hotkey: HotKey) -> String {
    let mut display = String::new();
    if hotkey.mods.contains(Modifiers::CONTROL) {
        display.push('⌃');
    }
    if hotkey.mods.contains(Modifiers::ALT) {
        display.push('⌥');
    }
    if hotkey.mods.contains(Modifiers::SHIFT) {
        display.push('⇧');
    }
    if hotkey.mods.contains(Modifiers::SUPER) {
        display.push('⌘');
    }

    let key = hotkey.key.to_string();
    let key = key
        .strip_prefix("Key")
        .or_else(|| key.strip_prefix("Digit"))
        .unwrap_or(&key);
    display.push_str(&key.to_uppercase());
    display
}

fn normalize_text(text: &str) -> String {
    text.lines()
        .map(str::trim)
        .filter(|line| !line.is_empty())
        .collect::<Vec<_>>()
        .join("\n")
}

fn preview_text(text: &str, max_chars: usize) -> String {
    let mut preview: String = text.chars().take(max_chars).collect();
    if text.chars().count() > max_chars {
        preview.push_str("\n…");
    }
    preview
}

fn helper_path() -> PathBuf {
    if let Ok(path) = env::var("HANDY_OCR_HELPER") {
        return PathBuf::from(path);
    }

    if let Ok(executable) = env::current_exe()
        && let Some(macos_dir) = executable.parent()
    {
        let bundled = macos_dir
            .parent()
            .map(|contents| contents.join("Resources/handy-ocr-helper"));
        if let Some(path) = bundled.filter(|path| path.is_file()) {
            return path;
        }
    }

    PathBuf::from(env!("HANDY_OCR_BUILD_HELPER"))
}

fn request_shortcut(current: &str) -> Result<Option<String>, String> {
    let output = Command::new(helper_path())
        .args(["settings", current])
        .output()
        .map_err(|error| format!("The settings window could not be opened.\n\n{error}"))?;

    if output.status.code() == Some(2) {
        return Ok(None);
    }
    if !output.status.success() {
        let detail = String::from_utf8_lossy(&output.stderr).trim().to_string();
        return Err(if detail.is_empty() {
            "The settings window closed unexpectedly.".to_string()
        } else {
            detail
        });
    }

    let value = String::from_utf8_lossy(&output.stdout).trim().to_string();
    Ok((!value.is_empty()).then_some(value))
}

fn show_alert(kind: &str, title: &str, message: &str) -> Result<(), String> {
    let status = Command::new(helper_path())
        .args(["alert", kind, title, message])
        .status()
        .map_err(|error| format!("The result dialog could not be displayed: {error}"))?;
    if status.success() {
        Ok(())
    } else {
        Err("The result dialog process failed.".to_string())
    }
}

fn show_alert_best_effort(kind: &str, title: &str, message: &str) {
    if let Err(error) = show_alert(kind, title, message) {
        eprintln!("{title}: {message}\n{error}");
    }
}

fn config_path() -> Option<PathBuf> {
    env::var_os("HOME").map(|home| {
        PathBuf::from(home)
            .join("Library")
            .join("Application Support")
            .join("HandyOCR")
            .join("shortcut.txt")
    })
}

fn load_shortcut() -> Option<String> {
    let path = config_path()?;
    let value = fs::read_to_string(path).ok()?;
    let value = value.trim();
    (!value.is_empty()).then(|| value.to_string())
}

fn save_shortcut(value: &str) -> Result<(), String> {
    let path =
        config_path().ok_or_else(|| "The user home directory could not be found.".to_string())?;
    let directory = path
        .parent()
        .ok_or_else(|| "The settings directory path is invalid.".to_string())?;
    fs::create_dir_all(directory)
        .map_err(|error| format!("The settings directory could not be created: {error}"))?;

    let temporary = path.with_extension("tmp");
    fs::write(&temporary, value.trim())
        .map_err(|error| format!("The settings file could not be written: {error}"))?;
    fs::rename(&temporary, &path)
        .map_err(|error| format!("The settings file could not be saved: {error}"))
}

fn temporary_capture_path() -> PathBuf {
    let timestamp = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .unwrap_or_default()
        .as_nanos();
    env::temp_dir().join(format!("handy-ocr-{}-{timestamp}.png", std::process::id()))
}

fn status_icon() -> Result<Icon, String> {
    const SIZE: usize = 18;
    let mut rgba = vec![0_u8; SIZE * SIZE * 4];

    let mut pixel = |x: usize, y: usize| {
        let index = (y * SIZE + x) * 4;
        rgba[index] = 0;
        rgba[index + 1] = 0;
        rgba[index + 2] = 0;
        rgba[index + 3] = 255;
    };

    for coordinate in 3..8 {
        pixel(coordinate, 3);
        pixel(3, coordinate);
        pixel(SIZE - 1 - coordinate, 3);
        pixel(SIZE - 4, coordinate);
        pixel(coordinate, SIZE - 4);
        pixel(3, SIZE - 1 - coordinate);
        pixel(SIZE - 1 - coordinate, SIZE - 4);
        pixel(SIZE - 4, SIZE - 1 - coordinate);
    }
    for x in 6..12 {
        pixel(x, 7);
    }
    for y in 7..13 {
        pixel(8, y);
        pixel(9, y);
    }

    Icon::from_rgba(rgba, SIZE as u32, SIZE as u32)
        .map_err(|error| format!("Invalid status icon data: {error}"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn default_shortcut_is_command_shift_two() {
        let hotkey = parse_shortcut(DEFAULT_SHORTCUT).unwrap();
        assert!(hotkey.mods.contains(Modifiers::SUPER));
        assert!(hotkey.mods.contains(Modifiers::SHIFT));
        assert_eq!(display_shortcut(hotkey), "⇧⌘2");
    }

    #[test]
    fn symbolic_shortcut_is_supported() {
        let symbolic = parse_shortcut("⌘⇧2").unwrap();
        let textual = parse_shortcut("cmd+shift+2").unwrap();
        assert_eq!(symbolic, textual);
    }

    #[test]
    fn shortcut_requires_a_modifier() {
        assert!(parse_shortcut("2").is_err());
    }

    #[test]
    fn ocr_text_is_normalized() {
        assert_eq!(normalize_text(" first \n\n second  \n"), "first\nsecond");
    }

    #[test]
    fn preview_is_bounded() {
        assert_eq!(preview_text("abcdefgh", 4), "abcd\n…");
    }
}
