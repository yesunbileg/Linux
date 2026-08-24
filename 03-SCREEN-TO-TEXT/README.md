# SCREEN-TO-TEXT

The project-local OCR backend used by the YESKO GUI and hotkey integration.
It owns the capture pipeline (`slurp` → `grim` → `tesseract` → `wl-copy`),
while `02-GUI-DESIGN/` owns only the Screen to Text page and presentation code.

Run `bin/screen-to-text --self-test` to check the host dependencies without
opening a capture selector. The default language set is `eng+mon`; override it
with `SCREEN_TO_TEXT_LANGUAGES`, for example `eng+rus`.
