//! AI-authored combos `0.py`..`9.py`, run on demand (Alt+Caps+digit).
//! Listing never executes combo code: the name is read textually.

use std::fs;
use std::path::PathBuf;
use std::process::Command;

use serde::Serialize;

use crate::util::{Context, Lock, Result, data_dir};

#[derive(Debug, Serialize)]
pub struct Combo {
    pub slot: u8,
    pub name: String,
}

fn path(slot: u8) -> PathBuf {
    data_dir().join("combos").join(format!("{slot}.py"))
}

/// First top-level `NAME = "..."` line, without evaluating Python.
pub fn name_of(source: &str) -> Option<String> {
    source.lines().find_map(|line| {
        let value = line.strip_prefix("NAME")?.trim_start().strip_prefix('=')?.trim();
        let quote = value.chars().next().filter(|c| *c == '"' || *c == '\'')?;
        value[1..].split(quote).next().map(str::to_string)
    })
}

pub fn list() -> Vec<Combo> {
    (0..10)
        .filter_map(|slot| {
            let source = fs::read_to_string(path(slot)).ok()?;
            let name = name_of(&source).unwrap_or_else(|| format!("Macro {slot}"));
            Some(Combo { slot, name })
        })
        .collect()
}

pub fn play(slot: u8) -> Result<()> {
    if slot > 9 {
        return Err("slot must be 0..9".into());
    }
    let file = path(slot);
    if !file.is_file() {
        return Err(format!("combo slot {slot} is empty"));
    }
    let Some(_lock) = Lock::try_acquire("macro")? else {
        return Err("another combo is still running".into());
    };
    let status = Command::new("python3")
        .args([
            "-B",
            "-c",
            "import runpy, sys; runpy.run_path(sys.argv[1])['run']()",
        ])
        .arg(&file)
        .status()
        .ctx("run python3")?;
    status
        .success()
        .then_some(())
        .ok_or_else(|| format!("combo {slot} failed ({status})"))
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn reads_name_without_running() {
        assert_eq!(
            name_of("import os\nNAME = 'Copy all'\n").as_deref(),
            Some("Copy all")
        );
        assert_eq!(name_of("NAME = os.system('x')"), None);
    }
}
