-- Screenshot shortcuts owned by the YESKO dashboard integration.
-- S copies a selected region with Caelestia's native picker; E opens Satty.

local source = debug.getinfo(1, "S").source:sub(2)
local feature_dir = source:gsub("/hypr/screenshot%-hotkeys%.lua$", "")
local frozen_capture = feature_dir .. "/scripts/capture-frozen-region"

hl.unbind("SUPER + SHIFT + S")
hl.unbind("SUPER + SHIFT + E")

hl.layer_rule({
    match = { namespace = "yesko-frozen-screenshot" },
    no_anim = true,
})

hl.bind(
    "SUPER + SHIFT + S",
    hl.dsp.exec_cmd("qs -c caelestia ipc call picker openFreezeClip")
)

hl.bind(
    "SUPER + SHIFT + E",
    hl.dsp.exec_cmd('grim -g "$(slurp)" - | satty -f - --copy-command wl-copy --output-filename "$HOME/Pictures/Screenshots/satty-$(date +%Y%m%d-%H%M%S).png"')
)
