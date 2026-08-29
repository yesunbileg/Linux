-- Capture the current session once. One-shot helpers use the runtime file and
-- fall back to live discovery only when the cached socket becomes stale.
local source = debug.getinfo(1, "S").source
local root = source:match("^@(.+)/hypr/session%-environment%.lua$")

if root then
    hl.on("hyprland.start", function()
        hl.exec_cmd("env YESKO_HYPRLAND_CONFIG_PROVIDER=lua " .. root .. "/bin/capture-hyprland-session")
    end)
end
