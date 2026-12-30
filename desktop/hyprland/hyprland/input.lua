local vars = require("variables")

hl.config({
    input = {
        kb_layout          = "us,mn",
        kb_options         = "lv3:ralt_alt",
        numlock_by_default = false,
        repeat_delay       = 250,
        repeat_rate        = 35,
        focus_on_close     = 1,

        touchpad           = {
            natural_scroll       = true,
            disable_while_typing = vars.touchpadDisableTyping,
            scroll_factor        = vars.touchpadScrollFactor,
        },
    },

    binds = {
        scroll_event_delay = 0,
    },

    cursor = {
        hotspot_padding = 1,
    },
})

-- Hyprland emits XKB keycodes for both sides of Alt and Shift.
local layoutModifiers = {
    [50]  = "shift", -- Left Shift
    [62]  = "shift", -- Right Shift
    [64]  = "alt",   -- Left Alt
    [108] = "alt",   -- Right Alt
}
local pressedKeys = {}
local firstModifier
local switchOnRelease = false

-- The input event is delivered before Hyprland updates its keybind state.
-- Reconcile earlier events on each new press; never let a missing release
-- indefinitely poison the next independent chord. A duplicate press from a
-- second keyboard is ambiguous, so cancel that chord rather than switch.
local otherModifiers = { 37, 105, 50, 62, 64, 108, 133, 134 }
local function resetCandidate()
    firstModifier = nil
    switchOnRelease = false
end

hl.on("input.keyboard.key", function(keycode, _, state)
    if state == 1 then
        for code in pairs(pressedKeys) do
            if not hl.is_key_down(code) then
                pressedKeys[code] = nil
                resetCandidate()
            end
        end
        if pressedKeys[keycode] or hl.is_key_down(keycode) then
            resetCandidate()
            pressedKeys[keycode] = true
            return
        end
        local modifier = layoutModifiers[keycode]
        if next(pressedKeys) == nil then
            local anotherHeld = false
            for _, code in ipairs(otherModifiers) do
                if code ~= keycode and hl.is_key_down(code) then anotherHeld = true end
            end
            firstModifier = not anotherHeld and modifier or nil
            switchOnRelease = false
        else
            switchOnRelease = firstModifier ~= nil and modifier ~= nil and firstModifier ~= modifier
            firstModifier = nil
        end
        pressedKeys[keycode] = true
    elseif state == 0 and pressedKeys[keycode] then
        pressedKeys[keycode] = nil
        if next(pressedKeys) == nil then
            local switch = switchOnRelease
            resetCandidate()
            if switch then
                for _, code in ipairs(otherModifiers) do
                    if code ~= keycode and hl.is_key_down(code) then return end
                end
                hl.exec_cmd("hyprctl switchxkblayout current next")
            end
        end
    end
end)
