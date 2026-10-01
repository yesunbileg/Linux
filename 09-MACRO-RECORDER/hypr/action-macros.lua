-- YESKO Action Macro hotkeys. Runtime work exists only while recording/playback is active.
local runner = "env YESKO_HYPRLAND_CONFIG_PROVIDER=lua ~/.local/bin/yesko-macro"

for number = 0, 9 do
    hl.bind("ALT + KP_" .. number, hl.dsp.exec_cmd(runner .. " play-hotkey --numpad " .. number))
end

hl.bind("ALT + F9", hl.dsp.exec_cmd(runner .. " toggle"))
