# SCREEN-TO-TEXT

The project-local OCR backend used by the YESKO GUI and hotkey integration.
It owns two local entry paths into one OCR pipeline:

- `Super+Shift+T` → select a one-off region with `slurp`.
- `Super+R` → capture the one region saved from YCC Input settings.

Both continue through atomic lock → `grim` → constant 20px padding → 1.5x
LANCZOS upscale → Tesseract TSV (`eng+mon`, PSM 3) → overall-confidence
gate/layout reconstruction → conservative normalization → `wl-copy`.

The capture image and all intermediate files live only in a private temporary
directory and are removed after each run. `01-YCC-CORE/02-GUI-DESIGN/` owns only
the Screen to Text presentation code.

Run `bin/screen-to-text --self-test` to check the host dependencies without
opening a capture selector. The default language set is `eng+mon`; override it
with `SCREEN_TO_TEXT_LANGUAGES` when another installed Tesseract language is
needed. The default overall median confidence threshold is 35. A single
low-confidence word is retained when the overall result is readable; an empty
or globally unreadable result never replaces the clipboard.

The single fixed region is stored in `config/capture-area.json`. Saving from
YCC validates whole-pixel X/Y/width/height values, atomically replaces that
file, and writes its previous value to `config/capture-area.backup.json`.
There is no area daemon, polling loop, or duplicated GUI-owned copy. Useful
direct commands are:

```text
bin/screen-to-text --area-status
bin/screen-to-text --area-save X Y WIDTH HEIGHT
bin/screen-to-text --area-select-save
bin/screen-to-text --saved-area
```

YCC uses `--area-select-save`: pressing **Set area** opens `slurp`, the user
draws the region with the mouse, and the resulting geometry is saved directly.
The numeric fields remain available only for precise later edits.

The selector expires after 60 seconds, capture after 10 seconds, OCR after 30
seconds, and clipboard delivery after 5 seconds. Override the existing
`SCREEN_TO_TEXT_SELECTION_TIMEOUT` and `SCREEN_TO_TEXT_COMMAND_TIMEOUT`, or the
granular capture/clipboard variables, when needed. Capture ownership uses an
atomic PID lock directory, so an orphaned selector cannot permanently block the
next capture. Cancellation and concurrent invocations are silent; success,
unreadable OCR, and actual backend failures use one minimal notification each.

The preprocessing helper uses Python Pillow (`python-pillow`), which is the
only added software dependency for the deterministic padding/upscale stage; no
device, daemon, cloud service, or background OCR runtime is required.
