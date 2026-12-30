-- YESKO restored settings

hl.config({
    input = {
        kb_layout = "us,mn",
        kb_options = "grp:alt_shift_toggle",
    },
})

hl.env("CAELESTIA_WALLPAPERS_DIR", "/mnt/work/Code/Linux/desktop/wallpapers")

for i = 1, 10 do
    local key = i % 10
    hl.unbind("SUPER + " .. key)
    hl.bind(
        "SUPER + " .. key,
        hl.dsp.exec_cmd("~/.config/hypr/scripts/switch-workspace-fast.sh " .. i)
    )
end

hl.unbind("SUPER + SHIFT + S")
hl.unbind("SUPER + SHIFT + E")
hl.unbind("SUPER + SHIFT + T")

hl.bind(
    "SUPER + SHIFT + S",
    hl.dsp.global("caelestia:screenshotFreezeClip")
)

hl.bind(
    "SUPER + SHIFT + E",
    hl.dsp.exec_cmd("caelestia screenshot -r -f")
)
