//! Android mirroring: a thin, shell-free front end over `adb` and `scrcpy`.

use std::io::Write;
use std::os::unix::process::CommandExt;
use std::process::{Command, Stdio};

use serde::Serialize;

use crate::util::{Context, Result, run};

#[derive(Debug, Serialize, PartialEq)]
pub struct Device {
    pub serial: String,
    pub model: String,
    pub connection: &'static str,
}

pub fn parse_devices(output: &str) -> Vec<Device> {
    output
        .lines()
        .filter_map(|line| {
            let mut parts = line.split_whitespace();
            let serial = parts.next()?;
            if parts.next()? != "device" || serial.starts_with("emulator-") {
                return None;
            }
            let fields: Vec<(&str, &str)> = parts.filter_map(|p| p.split_once(':')).collect();
            let connection = if fields.iter().any(|f| f.0 == "usb") {
                "USB"
            } else if serial.contains(':') || serial.contains("_adb-tls-connect") {
                "Wi-Fi"
            } else {
                return None;
            };
            let model = fields
                .iter()
                .find(|f| f.0 == "model")
                .map_or(serial, |f| f.1)
                .replace('_', " ");
            Some(Device {
                serial: serial.into(),
                model,
                connection,
            })
        })
        .collect()
}

pub fn devices() -> Result<Vec<Device>> {
    Ok(parse_devices(&run("timeout", &["5", "adb", "devices", "-l"])?))
}

/// `host[:port]`, defaulting to 5555. Rejects anything that could be a flag.
pub fn endpoint(raw: &str) -> Result<String> {
    let raw = raw.trim();
    let (host, port) = raw.rsplit_once(':').unwrap_or((raw, "5555"));
    let valid_host = !host.is_empty()
        && !host.starts_with('-')
        && host
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || ".-_".contains(c));
    match port.parse::<u16>() {
        Ok(port) if valid_host && port > 0 => Ok(format!("{host}:{port}")),
        _ => Err("expected IP[:port], e.g. 192.168.1.20:5555".into()),
    }
}

pub fn connect(raw: &str) -> Result<()> {
    let target = endpoint(raw)?;
    let out = run("timeout", &["15", "adb", "connect", &target])?;
    // adb exits 0 even when the connection fails.
    out.contains("connected to")
        .then_some(())
        .ok_or_else(|| out.trim().to_string())
}

/// The pairing code goes through stdin so it never shows up in `ps`.
pub fn pair(raw: &str, code: &str) -> Result<()> {
    let target = endpoint(raw)?;
    if code.len() != 6 || !code.bytes().all(|b| b.is_ascii_digit()) {
        return Err("pairing code is six digits".into());
    }
    let mut child = Command::new("timeout")
        .args(["30", "adb", "pair", &target])
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .ctx("run adb")?;
    writeln!(child.stdin.take().ok_or("no stdin")?, "{code}").ctx("send code")?;
    let out = child.wait_with_output().ctx("adb pair")?;
    String::from_utf8_lossy(&out.stdout)
        .contains("Successfully paired")
        .then_some(())
        .ok_or_else(|| "pairing failed".into())
}

#[derive(Debug, Default)]
pub struct Mirror {
    pub view_only: bool,
    pub audio: bool,
    pub quality: usize,
}

pub fn scrcpy_args(serial: &str, options: &Mirror) -> Vec<String> {
    const QUALITY: [(u32, &str, u32); 3] = [(1920, "8M", 60), (1280, "4M", 30), (800, "2M", 30)];
    let (size, rate, fps) = QUALITY[options.quality.min(2)];
    let mut args = vec![
        format!("--serial={serial}"),
        "--window-title=Phone".into(),
        format!("--max-size={size}"),
        format!("--video-bit-rate={rate}"),
        format!("--max-fps={fps}"),
    ];
    if options.view_only {
        args.push("--no-control".into());
    }
    if options.audio {
        args.extend(["--audio-source=output".into(), "--require-audio".into()]);
    } else {
        args.push("--no-audio".into());
    }
    args
}

/// Start scrcpy detached from the caller.
pub fn mirror(serial: &str, options: &Mirror) -> Result<()> {
    if !devices()?.iter().any(|d| d.serial == serial) {
        return Err("that phone is not connected".into());
    }
    Command::new("scrcpy")
        .args(scrcpy_args(serial, options))
        .stdin(Stdio::null())
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .process_group(0)
        .spawn()
        .ctx("start scrcpy")?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn parses_adb_output() {
        let out = "List of devices attached\nR5C usb:1-1 model:x\nR5C device usb:1-1 model:Galaxy_S23\n10.0.0.2:5555 device model:Pixel\nemulator-5554 device\nZZ unauthorized usb:2\n";
        let d = parse_devices(out);
        assert_eq!(d.len(), 2);
        assert_eq!((d[0].model.as_str(), d[0].connection), ("Galaxy S23", "USB"));
        assert_eq!(d[1].connection, "Wi-Fi");
    }

    #[test]
    fn endpoints() {
        assert_eq!(endpoint("10.0.0.2").unwrap(), "10.0.0.2:5555");
        for bad in ["-x", "a b", "h:0", "h:70000", ""] {
            assert!(endpoint(bad).is_err(), "{bad}");
        }
    }
}
