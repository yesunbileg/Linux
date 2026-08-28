-- YESKO Action Macro hotkeys. Runtime work exists only while recording/playback is active.
local runner = "env YESKO_HYPRLAND_CONFIG_PROVIDER=lua ~/.local/bin/yesko-macro"

for _, slot in ipairs({ 5, 6, 7, 8, 9, 0 }) do
    hl.bind("ALT + " .. slot, hl.dsp.exec_cmd(runner .. " play --slot " .. slot))
end

hl.bind("ALT + F9", hl.dsp.exec_cmd(runner .. " toggle"))
