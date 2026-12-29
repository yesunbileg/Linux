//! Privileged operations. `pkexec` runs the root-owned copy at [`HELPER`]; the
//! user-writable binary is never executed as root. Only fixed verbs are
//! accepted and no path or value comes from the caller or the environment.

use std::fs;
use std::os::unix::process::CommandExt;
use std::path::Path;
use std::process::Command;

use crate::util::{Context, Result, atomic_write, run};
use crate::{battery, dns};

pub const HELPER: &str = "/usr/local/libexec/yesko-root";
pub const VERBS: &[&str] = &[
    "battery-safe",
    "battery-full",
    "battery-auto",
    "battery-tick",
    "dns-on",
    "dns-off",
];

fn is_root() -> bool {
    // SAFETY: geteuid has no preconditions.
    unsafe { libc::geteuid() == 0 }
}

/// Run a verb as root, prompting graphically when needed.
pub fn elevate(verb: &str) -> Result<()> {
    if is_root() {
        return execute(verb);
    }
    if !Path::new(HELPER).is_file() {
        return Err("privileged helper missing: run `yesko install --system`".into());
    }
    let status = Command::new("pkexec")
        .args([HELPER, "root", verb])
        .status()
        .ctx("run pkexec")?;
    status.success().then_some(()).ok_or_else(|| match status.code() {
        Some(126 | 127) => "authorization was dismissed or denied".into(),
        _ => format!("{verb} failed ({status})"),
    })
}

pub fn execute(verb: &str) -> Result<()> {
    if !VERBS.contains(&verb) {
        return Err(format!("unknown privileged verb: {verb}"));
    }
    if !is_root() {
        return Err("`root` verbs require root".into());
    }
    let flag = Path::new(battery::ARMED);
    match verb {
        "dns-on" => dns::enable(),
        "dns-off" => dns::disable(),
        _ => {
            let dir = battery::find(Path::new("/sys/class/power_supply"))
                .ok_or("no battery with charge thresholds")?;
            match verb {
                "battery-safe" => {
                    battery::arm(flag, false)?;
                    timer(false);
                    battery::set(&dir, battery::SAFE)
                }
                "battery-full" => {
                    battery::arm(flag, false)?;
                    timer(false);
                    battery::set(&dir, battery::FULL)
                }
                "battery-auto" => {
                    battery::set(&dir, battery::FULL)?;
                    battery::arm(flag, true)?;
                    timer(true);
                    Ok(())
                }
                _ => {
                    if battery::tick(&dir, flag)? {
                        timer(false);
                    }
                    Ok(())
                }
            }
        }
    }
}

/// The timer only exists while armed: zero idle wakeups otherwise.
fn timer(on: bool) {
    let action = if on { "enable" } else { "disable" };
    let _ = run("systemctl", &[action, "--now", "yesko-battery.timer"]);
}

pub const SERVICE: &str = "[Unit]\nDescription=YESKO: return to 80% after a full charge\n\n[Service]\nType=oneshot\nExecStart=/usr/local/libexec/yesko-root root battery-tick\n";
pub const TIMER: &str = "[Unit]\nDescription=YESKO full-charge watcher (enabled only while armed)\n\n[Timer]\nOnActiveSec=1min\nOnUnitActiveSec=1min\nAccuracySec=15s\n\n[Install]\nWantedBy=timers.target\n";

/// One-time system installation, run as root via `pkexec`/`sudo`.
pub fn install_system() -> Result<()> {
    if !is_root() {
        let me = std::env::current_exe().ctx("locate binary")?;
        let error = Command::new("pkexec")
            .arg(me)
            .args(["install", "--system"])
            .exec();
        return Err(format!("run pkexec: {error}"));
    }
    let me = fs::read("/proc/self/exe").ctx("read own binary")?;
    atomic_write(Path::new(HELPER), &me, 0o755)?;
    atomic_write(
        Path::new("/etc/systemd/system/yesko-battery.service"),
        SERVICE.as_bytes(),
        0o644,
    )?;
    atomic_write(
        Path::new("/etc/systemd/system/yesko-battery.timer"),
        TIMER.as_bytes(),
        0o644,
    )?;
    run("systemctl", &["daemon-reload"])?;
    Ok(())
}
