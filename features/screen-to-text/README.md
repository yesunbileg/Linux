# SCREEN-TO-TEXT

The project-local OCR backend used by the YESKO GUI and hotkey integration.
It owns one local entry path into one OCR pipeline:

- `Super+Shift+T` → select a one-off region with the Caelestia picker.
- OCR uses the bundled official `tessdata_best` English model and
  `script/Cyrillic` model (stored as `mon.traineddata`) in `models/`, so
  recognition remains local and reproducible.

It continues through atomic lock → `grim` → constant 20px padding → 1.5x
LANCZOS upscale → Tesseract TSV (`eng+mon`, PSM 3) → overall-confidence
gate/layout reconstruction → conservative normalization → `wl-copy` → a short
`Copied` notification after clipboard delivery succeeds.

The capture image and all intermediate files live only in a private temporary
directory and are removed after each run. `01-YESKO-CORE/02-GUI-DESIGN/` owns only
the Screen to Text presentation code.

Run `bin/screen-to-text --self-test` to check the host dependencies without
opening a capture selector. The default language set is `eng+mon`; a custom
model directory and language set can be supplied together with
`SCREEN_TO_TEXT_TESSDATA_DIR` and `SCREEN_TO_TEXT_LANGUAGES`. The default
overall median confidence threshold is 35. A single
low-confidence word is retained when the overall result is readable; an empty
or globally unreadable result never replaces the clipboard.

The selector expires after 60 seconds, capture after 10 seconds, OCR after 30
seconds, and clipboard delivery after 5 seconds. Override the existing
`SCREEN_TO_TEXT_SELECTION_TIMEOUT` and `SCREEN_TO_TEXT_COMMAND_TIMEOUT`, or the
granular capture/clipboard variables, when needed. Capture ownership uses an
atomic PID lock directory, so an orphaned selector cannot permanently block the
next capture. Cancellation, concurrent invocations, and unreadable OCR are
silent; successful clipboard delivery gets one short notification, while
actual backend failures are written to stderr.

The preprocessing helper uses Python Pillow (`python-pillow`), which is the
only added software dependency for the deterministic padding/upscale stage; no
device, daemon, cloud service, or background OCR runtime is required.
