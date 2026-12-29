//! Screen to text: pick region -> pad + 1.5x -> Tesseract TSV -> clipboard.
//!
//! The picker is stock Caelestia: `caelestia screenshot region -q -s PATH`
//! blocks until the user finishes, so the old patched shell, the Python
//! `hyprctl layers` polling loop, Pillow and two helper scripts are gone.
//! Older CLIs fall back to `slurp` + `grim`.

use std::collections::BTreeMap;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};

use image::{DynamicImage, Rgba, RgbaImage, imageops};
use wl_clipboard_rs::copy::{MimeType, Options};

use crate::util::{Context, Lock, Result, data_dir, run, runtime_dir, which};

const PADDING: u32 = 20;
const MIN_MEDIAN_CONFIDENCE: f32 = 35.0;

struct Scratch(PathBuf);

impl Drop for Scratch {
    fn drop(&mut self) {
        let _ = fs::remove_dir_all(&self.0);
    }
}

pub fn screen_to_text() -> Result<()> {
    // A second key press while selecting is harmless.
    let Some(_lock) = Lock::try_acquire("ocr")? else {
        return Ok(());
    };
    let scratch = Scratch(runtime_dir()?.join(format!("ocr-{}", std::process::id())));
    fs::create_dir_all(&scratch.0).ctx("create scratch directory")?;
    let shot = scratch.0.join("region.png");
    if !capture(&shot)? {
        return Ok(()); // cancelled
    }
    let prepared = scratch.0.join("prepared.png");
    let source = image::open(&shot).ctx("read capture")?;
    prepare(&source).save(&prepared).ctx("write prepared image")?;
    let text = extract(&tesseract(&prepared)?, MIN_MEDIAN_CONFIDENCE);
    if text.is_empty() {
        return Ok(());
    }
    // Served by a detached child so the text survives this process.
    crate::clip::offer_detached(Options::new(), vec![(text.into_bytes(), MimeType::Text)])?;
    crate::util::notify("Screen to Text", "Copied");
    Ok(())
}

fn capture(target: &Path) -> Result<bool> {
    let path = target.to_str().ok_or("non UTF-8 runtime path")?;
    if which("caelestia").is_some() {
        let status = Command::new("caelestia")
            .args(["screenshot", "region", "-q", "-s", path])
            .stdin(Stdio::null())
            .status()
            .ctx("run caelestia")?;
        if status.success() {
            return Ok(target.metadata().is_ok_and(|m| m.len() > 0));
        }
        if which("slurp").is_none() {
            return Err("caelestia screenshot failed and slurp is not installed".into());
        }
    }
    let Ok(region) = run("slurp", &[]) else {
        return Ok(false);
    };
    run("grim", &["-g", region.trim(), path])?;
    Ok(true)
}

/// Constant black border, then Lanczos 1.5x (same recipe as the old pipeline).
pub fn prepare(source: &DynamicImage) -> RgbaImage {
    let src = source.to_rgba8();
    let mut canvas = RgbaImage::from_pixel(
        src.width() + 2 * PADDING,
        src.height() + 2 * PADDING,
        Rgba([0, 0, 0, 255]),
    );
    imageops::replace(&mut canvas, &src, PADDING.into(), PADDING.into());
    let scale = |v: u32| (v * 3).div_ceil(2);
    imageops::resize(
        &canvas,
        scale(canvas.width()),
        scale(canvas.height()),
        imageops::FilterType::Lanczos3,
    )
}

fn tesseract(image: &Path) -> Result<String> {
    let models = data_dir().join("tessdata");
    let mut args = vec![image.to_str().ok_or("non UTF-8 path")?, "stdout"];
    if models.join("mon.traineddata").is_file() {
        args.extend(["--tessdata-dir", models.to_str().ok_or("non UTF-8 path")?]);
    }
    args.extend([
        "-l",
        "eng+mon",
        "--oem",
        "1",
        "--psm",
        "3",
        "-c",
        "tessedit_create_tsv=1",
    ]);
    run("tesseract", &args)
}

/// Rebuild layout from TSV word rows. The median confidence gates the whole
/// result; individual weak words are kept.
pub fn extract(tsv: &str, min_confidence: f32) -> String {
    // (page, block, paragraph, line) -> (word number, text)
    let mut lines: BTreeMap<[u32; 4], Vec<(u32, &str)>> = BTreeMap::new();
    let mut confidence = Vec::new();
    for row in tsv.lines() {
        let f: Vec<&str> = row.splitn(12, '\t').collect();
        if f.len() != 12 || f[0] != "5" || f[11].trim().is_empty() {
            continue;
        }
        let Ok(conf) = f[10].parse::<f32>() else { continue };
        if !(0.0..=100.0).contains(&conf) {
            continue;
        }
        let n = |i: usize| f[i].parse::<u32>().unwrap_or(0);
        confidence.push(conf);
        lines
            .entry([n(1), n(2), n(3), n(4)])
            .or_default()
            .push((n(5), f[11].trim()));
    }
    if confidence.is_empty() {
        return String::new();
    }
    confidence.sort_by(f32::total_cmp);
    let mid = confidence.len() / 2;
    let median = if confidence.len() % 2 == 1 {
        confidence[mid]
    } else {
        (confidence[mid - 1] + confidence[mid]) / 2.0
    };
    if median < min_confidence {
        return String::new();
    }
    let mut out = String::new();
    let mut paragraph = None;
    for (key, mut words) in lines {
        words.sort_by_key(|w| w.0);
        let current = [key[0], key[1], key[2]];
        if let Some(previous) = paragraph {
            out.push('\n');
            if previous != current {
                out.push('\n');
            }
        }
        paragraph = Some(current);
        out.push_str(&words.iter().map(|w| w.1).collect::<Vec<_>>().join(" "));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn row(par: u32, line: u32, word: u32, conf: i32, text: &str) -> String {
        format!("5\t1\t1\t{par}\t{line}\t{word}\t0\t0\t1\t1\t{conf}\t{text}\n")
    }

    #[test]
    fn keeps_layout_and_weak_words() {
        let tsv = row(1, 1, 2, 90, "дэлхий")
            + &row(1, 1, 1, 95, "Сайн")
            + &row(1, 2, 1, 5, "weak")
            + &row(2, 1, 1, 80, "End");
        assert_eq!(extract(&tsv, 35.0), "Сайн дэлхий\nweak\n\nEnd");
    }

    #[test]
    fn unreadable_is_empty() {
        assert_eq!(
            extract(&(row(1, 1, 1, 10, "x") + &row(1, 1, 2, 20, "y")), 35.0),
            ""
        );
        assert_eq!(extract("level\tpage\n", 35.0), "");
    }

    #[test]
    fn pads_and_scales_like_before() {
        let img = DynamicImage::new_rgb8(2, 3);
        assert_eq!(prepare(&img).dimensions(), (63, 65));
    }
}
