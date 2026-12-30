local function safe_dofile(path)
    local ok, err = pcall(dofile, path)
    if not ok then
        print("[custom-guard] skipped " .. path .. ": " .. tostring(err))
    end
end

hl.config({
    input = {
        sensitivity = 0.63,
        accel_profile = "adaptive",
        touchpad = {
            scroll_factor = 2,
        },
    },
})

-- YESKO MONITOR OVERRIDE START
hl.monitor({
    output = "eDP-1",
    mode = "1920x1080@165",
    position = "0x0",
    scale = 1.25,
})
-- YESKO MONITOR OVERRIDE END

-- YESKO Windows Calculator: explicit class-scoped floating placement.
hl.window_rule({
    match = { class = "^(yesko-win-calc)$" },
    float = true,
    size = "360 600",
    move = "(monitor_w-window_w-16) 16",
})

-- YESKO RUNTIME: on-demand Hyprland session cache.
safe_dofile("/mnt/work/Code/Linux/core/runtime/hypr/session-environment.lua")

-- YESKO HOTKEY-TO-TEXT: project-local generated bindings.
safe_dofile("/mnt/work/Code/Linux/features/hotkey-to-text/hypr/text-hotkeys.lua")

-- YESKO_ANIME_ENGLISH_BEGIN
safe_dofile("/mnt/work/Code/Linux/features/anime-english/hypr/anime-english.lua")
-- YESKO_ANIME_ENGLISH_END

-- YESKO SCREEN-TO-TEXT: project-local OCR binding.
safe_dofile("/mnt/work/Code/Linux/features/screen-to-text/hypr/screen-to-text.lua")

-- YESKO DASHBOARD: screenshot hotkeys.
safe_dofile("/mnt/work/Code/Linux/core/cli/hypr/screenshot-hotkeys.lua")

-- YESKO_CONTROL_CENTER_BEGIN
hl.bind("XF86Calculator", hl.dsp.global("caelestia:yesko"))
hl.bind("SUPER + XF86Calculator", hl.dsp.exec_cmd("~/.local/bin/yesko-win-calc"))
-- YESKO_CONTROL_CENTER_END

-- YESKO yt-dlp folder picker (Zenity 4 delegates the chooser to xdg-desktop-portal-gtk)
hl.window_rule({
    match  = { class = "xdg-desktop-portal-gtk", title = "^Choose download folder$" },
    float  = true,
    size   = "860 560",
    center = true,
})
