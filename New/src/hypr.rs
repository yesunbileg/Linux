//! Hyprland socket1 client. No `hyprctl` process is spawned.
//!
//! Protocol (Hyprland `src/ipc/s1`): connect, write `flags/command args`, read
//! until the compositor closes. With the Lua config provider `dispatch X` is
//! evaluated as `hl.dispatch(X)` and `eval CODE` runs arbitrary Lua.

use std::io::{Read, Write};
use std::os::unix::net::UnixStream;
use std::path::{Path, PathBuf};
use std::time::Duration;

use serde::Deserialize;

use crate::util::{Context, Result, runtime_base};

const TIMEOUT: Duration = Duration::from_secs(2);
const REPLY_LIMIT: u64 = 4 * 1024 * 1024;
const TERMINALS: &[&str] = &[
    "kitty",
    "foot",
    "footclient",
    "alacritty",
    "org.wezfurlong.wezterm",
    "com.mitchellh.ghostty",
];

#[derive(Debug, Default, Deserialize)]
pub struct Window {
    #[serde(default)]
    pub address: String,
    #[serde(default)]
    pub class: String,
}

impl Window {
    pub fn is_terminal(&self) -> bool {
        TERMINALS.iter().any(|t| self.class.eq_ignore_ascii_case(t))
    }
}

pub struct Hypr {
    socket: PathBuf,
}

impl Hypr {
    /// Use `$HYPRLAND_INSTANCE_SIGNATURE`, else the newest instance that
    /// actually accepts connections (stale directories survive crashes).
    pub fn connect() -> Result<Hypr> {
        let base = runtime_base().join("hypr");
        if let Some(sig) = std::env::var_os("HYPRLAND_INSTANCE_SIGNATURE") {
            let socket = base.join(sig).join(".socket.sock");
            if UnixStream::connect(&socket).is_ok() {
                return Ok(Hypr { socket });
            }
        }
        let mut found: Vec<_> = std::fs::read_dir(&base)
            .ctx("Hyprland is not running")?
            .flatten()
            .filter_map(|e| {
                let socket = e.path().join(".socket.sock");
                let time = socket.metadata().ok()?.modified().ok()?;
                UnixStream::connect(&socket).ok()?;
                Some((time, socket))
            })
            .collect();
        found.sort();
        let (_, socket) = found.pop().ok_or("no live Hyprland instance")?;
        Ok(Hypr { socket })
    }

    #[cfg(test)]
    pub fn at(socket: &Path) -> Hypr {
        Hypr {
            socket: socket.into(),
        }
    }

    pub fn request(&self, request: &str) -> Result<String> {
        request_at(&self.socket, request)
    }

    fn expect_ok(&self, request: &str) -> Result<()> {
        let reply = self.request(request)?;
        if reply.trim() == "ok" {
            Ok(())
        } else {
            Err(format!("Hyprland rejected the request: {}", reply.trim()))
        }
    }

    pub fn eval(&self, lua: &str) -> Result<()> {
        self.expect_ok(&format!("eval {lua}"))
    }

    pub fn dispatch(&self, dispatcher: &str) -> Result<()> {
        self.expect_ok(&format!("dispatch {dispatcher}"))
    }

    pub fn active_window(&self) -> Result<Window> {
        let reply = self.request("j/activewindow")?;
        serde_json::from_str(&reply).ctx("parse active window")
    }

    /// Press a shortcut inside one specific window.
    pub fn send_shortcut(&self, mods: &str, key: &str, address: &str) -> Result<()> {
        if !is_address(address) {
            return Err("no target window".into());
        }
        self.dispatch(&format!(
            "hl.dsp.send_shortcut({{ mods = {}, key = {}, window = {} }})",
            lua_str(mods),
            lua_str(key),
            lua_str(&format!("address:{address}"))
        ))
    }

    /// `reload`, then fail if the new configuration produced errors.
    pub fn reload_checked(&self) -> Result<()> {
        self.expect_ok("reload")?;
        let errors = self.request("configerrors")?;
        if errors.trim().is_empty() {
            Ok(())
        } else {
            Err(format!("Hyprland config errors: {}", errors.trim()))
        }
    }
}

fn request_at(socket: &Path, request: &str) -> Result<String> {
    let mut stream = UnixStream::connect(socket).ctx("connect to Hyprland")?;
    stream.set_read_timeout(Some(TIMEOUT)).ctx("set timeout")?;
    stream.set_write_timeout(Some(TIMEOUT)).ctx("set timeout")?;
    stream.write_all(request.as_bytes()).ctx("send to Hyprland")?;
    let mut reply = Vec::new();
    stream
        .take(REPLY_LIMIT)
        .read_to_end(&mut reply)
        .ctx("read from Hyprland")?;
    Ok(String::from_utf8_lossy(&reply).into_owned())
}

fn is_address(address: &str) -> bool {
    address.strip_prefix("0x").is_some_and(|hex| {
        !hex.is_empty() && hex.len() <= 16 && hex.bytes().all(|b| b.is_ascii_hexdigit()) && hex != "0"
    })
}

/// Encode as a Lua string literal; safe for any input.
pub fn lua_str(value: &str) -> String {
    let mut out = String::with_capacity(value.len() + 2);
    out.push('"');
    for c in value.chars() {
        match c {
            '"' => out.push_str("\\\""),
            '\\' => out.push_str("\\\\"),
            '\n' => out.push_str("\\n"),
            // Three digits so a following digit is never absorbed.
            c if c.is_ascii_control() => out.push_str(&format!("\\{:03}", c as u32)),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::os::unix::net::UnixListener;

    #[test]
    fn lua_strings_cannot_break_out() {
        assert_eq!(lua_str("a\"b\\c\n\u{1}2"), r#""a\"b\\c\n\0012""#);
    }

    #[test]
    fn rejects_bad_addresses() {
        assert!(is_address("0x55d1c0"));
        for bad in ["0x0", "0x", "55", "0x1; x", "0x11111111111111111"] {
            assert!(!is_address(bad), "{bad}");
        }
    }

    #[test]
    fn talks_the_socket_protocol() {
        let dir = std::env::current_dir().unwrap().join("target/test-ipc");
        std::fs::create_dir_all(&dir).unwrap();
        let path = dir.join(format!("{}.sock", std::process::id()));
        let _ = std::fs::remove_file(&path);
        let server = UnixListener::bind(&path).unwrap();
        let thread = std::thread::spawn(move || {
            let mut seen = Vec::new();
            for reply in [r#"{"address":"0xabc","class":"Kitty"}"#, "ok", "error: nope"] {
                let (mut stream, _) = server.accept().unwrap();
                let mut buf = [0; 512];
                let n = stream.read(&mut buf).unwrap();
                seen.push(String::from_utf8_lossy(&buf[..n]).into_owned());
                stream.write_all(reply.as_bytes()).unwrap();
            }
            seen
        });
        let hypr = Hypr::at(&path);
        let window = hypr.active_window().unwrap();
        assert!(window.is_terminal());
        hypr.send_shortcut("CTRL SHIFT", "V", &window.address).unwrap();
        assert!(hypr.eval("x()").unwrap_err().contains("nope"));
        let seen = thread.join().unwrap();
        assert_eq!(seen[0], "j/activewindow");
        assert_eq!(
            seen[1],
            r#"dispatch hl.dsp.send_shortcut({ mods = "CTRL SHIFT", key = "V", window = "address:0xabc" })"#
        );
        let _ = std::fs::remove_file(path);
    }
}
