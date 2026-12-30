//! Paste something without destroying the user's clipboard.
//!
//! Snapshot every MIME representation, offer the payload (flagged sensitive so
//! `wl-paste --watch cliphist store` skips it), send the paste shortcut to the
//! original window, then restore. Uses data-control via `wl-clipboard-rs`, so
//! the old C++ helper and the bash `WAYLAND_DEBUG` log scraping are gone.

use std::io::Read;
use std::time::Duration;

use wl_clipboard_rs::copy::{self, MimeSource, MimeType, Options, Source};
use wl_clipboard_rs::paste::{self, ClipboardType, Seat};

use crate::hypr::Hypr;
use crate::util::{Context, Lock, Result};

const MAX_TYPES: usize = 64;
const MAX_BYTES: u64 = 128 * 1024 * 1024;
const PASTE_GRACE: Duration = Duration::from_millis(350);

type Offer = Vec<(Vec<u8>, MimeType)>;

fn sources(offer: Offer) -> Vec<MimeSource> {
    offer
        .into_iter()
        .map(|(bytes, mime_type)| MimeSource {
            source: Source::Bytes(bytes.into()),
            mime_type,
        })
        .collect()
}

/// Publish a selection owned by a forked child that exits when replaced.
pub fn offer_detached(mut options: Options, offer: Offer) -> Result<()> {
    options.foreground(true);
    let prepared = options.prepare_copy_multi(sources(offer)).ctx("set clipboard")?;
    // SAFETY: the process is single threaded here; the child only serves the
    // prepared selection and leaves through `_exit`.
    match unsafe { libc::fork() } {
        -1 => Err("fork failed".into()),
        0 => {
            // A long-lived clipboard owner must not keep our locks held.
            crate::util::close_lock_descriptors();
            // SAFETY: detach from the caller's session and stdio.
            unsafe {
                libc::setsid();
                let null = libc::open(c"/dev/null".as_ptr(), libc::O_RDWR);
                for fd in 0..3 {
                    libc::dup2(null, fd);
                }
            }
            let code = i32::from(prepared.serve().is_err());
            // SAFETY: skip destructors shared with the parent.
            unsafe { libc::_exit(code) }
        }
        _ => {
            // The child owns the Wayland objects now.
            std::mem::forget(prepared);
            Ok(())
        }
    }
}

fn read(mime: &str, limit: u64) -> Result<Vec<u8>> {
    let (pipe, _) = paste::get_contents(
        ClipboardType::Regular,
        Seat::Unspecified,
        paste::MimeType::Specific(mime),
    )
    .ctx("read clipboard")?;
    let mut bytes = Vec::new();
    pipe.take(limit + 1)
        .read_to_end(&mut bytes)
        .ctx("read clipboard")?;
    if bytes.len() as u64 > limit {
        return Err("clipboard is too large to preserve".into());
    }
    Ok(bytes)
}

/// Every representation of the current selection; empty when nothing is copied.
fn snapshot() -> Result<Offer> {
    let types = match paste::get_mime_types_ordered(ClipboardType::Regular, Seat::Unspecified) {
        Ok(types) => types,
        Err(paste::Error::ClipboardEmpty | paste::Error::NoSeats) => return Ok(Vec::new()),
        Err(e) => return Err(format!("inspect clipboard: {e}")),
    };
    if types.len() > MAX_TYPES {
        return Err("clipboard has too many formats to preserve".into());
    }
    let mut left = MAX_BYTES;
    let mut offer = Vec::new();
    for mime in types {
        let bytes = read(&mime, left)?;
        left -= bytes.len() as u64;
        offer.push((bytes, MimeType::Specific(mime)));
    }
    Ok(offer)
}

/// Paste `payload` into the focused window and put the old clipboard back.
pub fn paste_transaction(payload: Vec<u8>, mime: &str) -> Result<()> {
    let _lock = Lock::acquire("clipboard")?;
    let hypr = Hypr::connect()?;
    let window = hypr.active_window()?;
    if window.address.is_empty() {
        return Err("no focused window".into());
    }
    // Nothing is mutated unless the old selection can be fully preserved.
    let previous = snapshot()?;

    let mut options = Options::new();
    options.sensitive(true);
    let is_text = mime.starts_with("text/");
    let offered = if is_text {
        MimeType::Text
    } else {
        MimeType::Specific(mime.into())
    };
    // Its own child process (no threads, so later forks stay sound); it exits
    // as soon as the restore below replaces the selection.
    offer_detached(options, vec![(payload.clone(), offered)])?;

    let check = if is_text { "text/plain;charset=utf-8" } else { mime };
    let pasted = (|| {
        if hypr.active_window()?.address != window.address {
            return Err("focus changed before paste".into());
        }
        // Terminals paste text with Ctrl+Shift+V; images are read by the app.
        let mods = if is_text && window.is_terminal() {
            "CTRL SHIFT"
        } else {
            "CTRL"
        };
        hypr.send_shortcut(mods, "V", &window.address)?;
        std::thread::sleep(PASTE_GRACE);
        Ok(())
    })();

    // Never overwrite something the user copied in the meantime.
    let still_ours = read(check, payload.len() as u64).is_ok_and(|now| now == payload);
    if still_ours {
        if previous.is_empty() {
            copy::clear(copy::ClipboardType::Regular, copy::Seat::All).ctx("clear clipboard")?;
        } else {
            let mut restore = Options::new();
            restore.sensitive(true).omit_additional_text_mime_types(true);
            offer_detached(restore, previous)?;
        }
    }
    pasted
}
