-- Screenshot shortcuts owned by the YESKO dashboard integration.
-- S copies a selected region; E opens a selected region in the editor.

hl.unbind("SUPER + SHIFT + S")
hl.unbind("SUPER + SHIFT + E")

hl.bind(
    "SUPER + SHIFT + S",
    hl.dsp.global("caelestia:screenshotFreezeClip")
)

hl.bind(
    "SUPER + SHIFT + E",
    hl.dsp.exec_cmd("caelestia screenshot -r -f")
)
