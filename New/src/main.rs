//! `yesko`: the whole control center as one on-demand native binary.

mod battery;
mod clip;
mod dns;
mod hotkeys;
mod hypr;
mod install;
mod macros;
mod ocr;
mod phone;
mod root;
mod touchpad;
mod util;

use std::io::Read;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::{Command, ExitCode};

use serde_json::{Value, json};
use util::{Context, Result};

const USAGE: &str = "usage: yesko <command>
  status                               JSON snapshot for the UI
  ui                                   open the Quickshell window
  ocr                                  select a region, copy its text
  hotkey list | set KEY TEXT|- | delete KEY | run KEY | apply
  history N                            paste clipboard history entry 1..10
  macro list | play N
  battery status | safe | full | auto
  dns status | on | off
  touchpad daemon | shortcut KEYS | pointer flat|adaptive SENS SCROLL
  phone list | connect HOST[:PORT] | pair HOST:PORT (code on stdin)
  phone mirror SERIAL [--view-only] [--audio] [--quality 0|1|2]
  doctor                               check dependencies
  install [--system]
  migrate OLD_CHECKOUT";

fn status() -> Value {
    let touchpad = touchpad::load();
    json!({
        "battery": battery::status(),
        "dns": { "enabled": dns::enabled() },
        "hotkeys": hotkeys::list(),
        "macros": macros::list(),
        "touchpad": touchpad,
        "hyprland": hypr::Hypr::connect().is_ok(),
    })
}

/// (program, needed for)
const DEPENDENCIES: &[(&str, &str)] = &[
    ("qs", "UI"),
    ("caelestia", "OCR region picker"),
    ("tesseract", "OCR"),
    ("cliphist", "history paste"),
    ("python3", "macros"),
    ("adb", "phone"),
    ("scrcpy", "phone mirror"),
    ("pkexec", "battery and DNS"),
    ("notify-send", "notifications"),
];

fn doctor() -> Value {
    let checks: Vec<Value> = DEPENDENCIES
        .iter()
        .map(|(name, why)| json!({ "name": name, "for": why, "ok": util::which(name).is_some() }))
        .collect();
    json!({
        "dependencies": checks,
        "hyprland": hypr::Hypr::connect().is_ok(),
        "rootHelper": Path::new(root::HELPER).is_file(),
    })
}

fn print_json(value: &impl serde::Serialize) -> Result<()> {
    println!("{}", serde_json::to_string(value).ctx("encode JSON")?);
    Ok(())
}

fn number<T: std::str::FromStr>(value: &str) -> Result<T> {
    value.parse().map_err(|_| format!("not a valid number: {value}"))
}

fn dispatch(args: &[&str]) -> Result<()> {
    match args {
        ["status"] => print_json(&status()),
        ["doctor"] => print_json(&doctor()),
        ["ui"] => Err(format!(
            "run qs: {}",
            Command::new("qs").args(["-c", "yesko", "-n", "-d"]).exec()
        )),
        ["ocr"] => ocr::screen_to_text(),

        ["hotkey", "list"] => print_json(&hotkeys::list()),
        ["hotkey", "apply"] => hotkeys::apply(),
        ["hotkey", "set", key, "-"] => {
            let mut text = String::new();
            std::io::stdin()
                .take(1 << 20)
                .read_to_string(&mut text)
                .ctx("read stdin")?;
            hotkeys::set(key, &text).map(drop)
        }
        ["hotkey", "set", key, text] => hotkeys::set(key, text).map(drop),
        ["hotkey", "delete", key] => hotkeys::delete(key),
        ["hotkey", "run", key] => hotkeys::run_snippet(key),
        ["history", slot] => hotkeys::run_history(number(slot)?),

        ["macro", "list"] => print_json(&macros::list()),
        ["macro", "play", slot] => macros::play(number(slot)?),

        ["battery", "status"] => print_json(&battery::status()),
        ["battery", mode @ ("safe" | "full" | "auto")] => root::elevate(&format!("battery-{mode}")),
        ["dns", "status"] => print_json(&json!({ "enabled": dns::enabled() })),
        ["dns", mode @ ("on" | "off")] => root::elevate(&format!("dns-{mode}")),
        ["root", verb] => root::execute(verb),

        ["touchpad", "daemon"] => touchpad::daemon(),
        ["touchpad", "shortcut", keys] => touchpad::set_tap_shortcut(keys),
        ["touchpad", "pointer", profile, sensitivity, scroll] => {
            touchpad::set_pointer(profile, number(sensitivity)?, number(scroll)?)
        }

        ["phone", "list"] => print_json(&phone::devices()?),
        ["phone", "connect", target] => phone::connect(target),
        ["phone", "pair", target] => {
            let mut code = String::new();
            std::io::stdin().read_line(&mut code).ctx("read code")?;
            phone::pair(target, code.trim())
        }
        ["phone", "mirror", serial, flags @ ..] => {
            let mut options = phone::Mirror::default();
            let mut flags = flags.iter();
            while let Some(flag) = flags.next() {
                match *flag {
                    "--view-only" => options.view_only = true,
                    "--audio" => options.audio = true,
                    "--quality" => options.quality = number(flags.next().ok_or("--quality needs a value")?)?,
                    other => return Err(format!("unknown option {other}")),
                }
            }
            phone::mirror(serial, &options)
        }

        ["install"] => install::install_user(),
        ["install", "--system"] => root::install_system(),
        ["migrate", old] => {
            let copied = install::migrate(Path::new(old))?;
            println!("Copied {copied} files");
            hotkeys::apply()
        }
        ["help" | "-h" | "--help"] => {
            println!("{USAGE}");
            Ok(())
        }
        _ => Err(USAGE.into()),
    }
}

fn main() -> ExitCode {
    let owned: Vec<String> = std::env::args().skip(1).collect();
    let args: Vec<&str> = owned.iter().map(String::as_str).collect();
    match dispatch(&args) {
        Ok(()) => ExitCode::SUCCESS,
        Err(error) => {
            eprintln!("yesko: {error}");
            // Hotkey-launched commands have no terminal to show errors on.
            if matches!(args.first(), Some(&("ocr" | "hotkey" | "history" | "macro"))) {
                util::notify("YESKO", &error);
            }
            ExitCode::FAILURE
        }
    }
}
