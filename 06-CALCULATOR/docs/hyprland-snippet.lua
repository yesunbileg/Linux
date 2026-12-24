-- Prepared/now applied to ~/.config/caelestia/hypr-user.lua after audit.
-- Keep this class-scoped; do not broaden it to all Qt applications.
hl.window_rule({
    match = { class = "^(yesko-win-calc)$" },
    float = true,
    size = "360 600",
    move = "(monitor_w-window_w-16) 16",
})
