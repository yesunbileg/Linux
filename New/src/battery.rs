//! Charge thresholds through sysfs. Reading is unprivileged; writing happens in
//! the root-owned copy of this binary (see `root.rs`).

use std::fs;
use std::path::{Path, PathBuf};

use serde::Serialize;

use crate::util::{Context, Result, atomic_write};

pub const SAFE: (u8, u8) = (75, 80);
pub const FULL: (u8, u8) = (95, 100);
/// Root-owned flag: "go back to SAFE once 100% is reached".
pub const ARMED: &str = "/var/lib/yesko/battery-auto";

#[derive(Debug, Default, Serialize)]
pub struct Status {
    pub present: bool,
    pub capacity: Option<u8>,
    pub state: String,
    pub start: Option<u8>,
    pub end: Option<u8>,
    pub policy: Option<String>,
    pub mode: &'static str,
}

/// First `BAT*` that exposes charge thresholds.
pub fn find(root: &Path) -> Option<PathBuf> {
    let mut all: Vec<_> = fs::read_dir(root)
        .ok()?
        .flatten()
        .map(|e| e.path())
        .filter(|p| p.join("charge_control_end_threshold").is_file())
        .collect();
    all.sort();
    all.into_iter().next()
}

fn text(dir: &Path, name: &str) -> Option<String> {
    fs::read_to_string(dir.join(name))
        .ok()
        .map(|s| s.trim().to_string())
}

fn number(dir: &Path, name: &str) -> Option<u8> {
    text(dir, name)?.parse().ok()
}

fn active_policy(dir: &Path) -> Option<String> {
    let types = text(dir, "charge_types")?;
    let start = types.find('[')? + 1;
    let end = types[start..].find(']')? + start;
    Some(types[start..end].to_string())
}

pub fn read(dir: &Path, armed: bool) -> Status {
    let (start, end) = (
        number(dir, "charge_control_start_threshold"),
        number(dir, "charge_control_end_threshold"),
    );
    let policy = active_policy(dir);
    // Thresholds only take effect when firmware is in Custom mode (Dell).
    let mode = if policy.as_deref().is_some_and(|p| p != "Custom") {
        "inactive"
    } else if armed {
        "auto"
    } else {
        match end {
            Some(100) => "full",
            Some(e) if e <= 85 => "safe",
            _ => "custom",
        }
    };
    Status {
        present: true,
        capacity: number(dir, "capacity"),
        state: text(dir, "status").unwrap_or_default(),
        start,
        end,
        policy,
        mode,
    }
}

pub fn status() -> Status {
    find(Path::new("/sys/class/power_supply"))
        .map(|d| read(&d, Path::new(ARMED).exists()))
        .unwrap_or_default()
}

/// Write both thresholds in an order the kernel accepts, then verify by reading.
pub fn set(dir: &Path, (start, end): (u8, u8)) -> Result<()> {
    let write = |name: &str, value: u8| fs::write(dir.join(name), format!("{value}\n")).ctx(name);
    let current_end = number(dir, "charge_control_end_threshold").ok_or("cannot read thresholds")?;
    if start >= current_end {
        write("charge_control_end_threshold", end)?;
        write("charge_control_start_threshold", start)?;
    } else {
        write("charge_control_start_threshold", start)?;
        write("charge_control_end_threshold", end)?;
    }
    if active_policy(dir).is_some_and(|p| p != "Custom") {
        write_policy(dir)?;
        // Some firmware resets thresholds when the policy changes.
        write("charge_control_end_threshold", end)?;
        write("charge_control_start_threshold", start)?;
    }
    let got = (
        number(dir, "charge_control_start_threshold"),
        number(dir, "charge_control_end_threshold"),
    );
    if got != (Some(start), Some(end)) {
        return Err(format!("firmware did not accept {start}/{end}"));
    }
    Ok(())
}

fn write_policy(dir: &Path) -> Result<()> {
    fs::write(dir.join("charge_types"), "Custom\n").ctx("charge_types")
}

pub fn arm(flag: &Path, on: bool) -> Result<()> {
    if on {
        atomic_write(flag, b"armed\n", 0o644)
    } else if flag.exists() {
        fs::remove_file(flag).ctx("disarm")
    } else {
        Ok(())
    }
}

/// Timer body: restore protection after a one-off full charge. Returns true
/// when it switched.
pub fn tick(dir: &Path, flag: &Path) -> Result<bool> {
    if !flag.exists() || number(dir, "capacity").is_none_or(|c| c < 100) {
        return Ok(false);
    }
    set(dir, SAFE)?;
    arm(flag, false)?;
    Ok(true)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn fake(name: &str) -> PathBuf {
        let dir = std::env::current_dir()
            .unwrap()
            .join(format!("target/test-bat-{name}/BAT0"));
        fs::create_dir_all(&dir).unwrap();
        for (file, value) in [
            ("charge_control_start_threshold", "75"),
            ("charge_control_end_threshold", "80"),
            ("capacity", "100"),
            ("status", "Full"),
        ] {
            fs::write(dir.join(file), value).unwrap();
        }
        dir
    }

    #[test]
    fn full_then_auto_return() {
        let dir = fake("auto");
        let flag = dir.join("armed");
        assert_eq!(read(&dir, false).mode, "safe");
        set(&dir, FULL).unwrap();
        assert_eq!(read(&dir, false).mode, "full");
        assert!(!tick(&dir, &flag).unwrap(), "not armed");
        arm(&flag, true).unwrap();
        assert!(tick(&dir, &flag).unwrap());
        assert_eq!(read(&dir, flag.exists()).end, Some(80));
    }

    #[test]
    fn non_custom_firmware_is_reported() {
        let dir = fake("policy");
        fs::write(dir.join("charge_types"), "[Fast] Custom").unwrap();
        assert_eq!(read(&dir, false).mode, "inactive");
        assert_eq!(find(dir.parent().unwrap()), Some(dir));
    }
}
