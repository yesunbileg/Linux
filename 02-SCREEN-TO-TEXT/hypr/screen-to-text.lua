-- Screen to Text owns its global OCR shortcut.
-- Keep the binding in the active Lua provider so it survives config layout changes.
-- Super+Shift+T selects a one-off area. Super+R captures the single area saved
-- in YCC. Remove stale variants before declaring the two owned bindings.
hl.unbind("SUPER + R")
hl.unbind("SUPER + SHIFT + R")
hl.unbind("SUPER + SHIFT + T")
hl.bind("SUPER + SHIFT + T", hl.dsp.exec_cmd("~/.local/bin/screen-to-text"))
hl.bind("SUPER + R", hl.dsp.exec_cmd("~/.local/bin/screen-to-text --saved-area"))
