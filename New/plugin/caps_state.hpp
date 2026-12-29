#pragma once
#include <array>
#include <string>
#include <linux/input-event-codes.h>

// Physical key positions keep shortcuts independent of Caps state and US/MN layout.
inline std::string capsToken(unsigned key) {
    constexpr unsigned letters[] = {KEY_A,KEY_B,KEY_C,KEY_D,KEY_E,KEY_F,KEY_G,KEY_H,KEY_I,KEY_J,KEY_K,KEY_L,KEY_M,
                                    KEY_N,KEY_O,KEY_P,KEY_Q,KEY_R,KEY_S,KEY_T,KEY_U,KEY_V,KEY_W,KEY_X,KEY_Y,KEY_Z};
    for (unsigned i = 0; i < 26; ++i)
        if (key == letters[i]) return std::string(1, 'a' + i);
    if (key >= KEY_1 && key <= KEY_9) return std::string(1, '1' + key - KEY_1);
    if (key == KEY_0 || key == KEY_KP0) return "0";
    constexpr unsigned keypad[] = {KEY_KP1, KEY_KP2, KEY_KP3, KEY_KP4, KEY_KP5, KEY_KP6, KEY_KP7, KEY_KP8, KEY_KP9};
    for (unsigned i = 0; i < 9; ++i)
        if (key == keypad[i]) return std::string(1, '1' + i);
    return {};
}

struct CapsResult { bool consume = false, toggle = false; std::string action; };

class CapsState {
    bool held = false, used = false;
    std::array<bool, KEY_MAX + 1> pressed{}, swallowed{};
  public:
    bool capsHeld() const { return held; }
    bool altHeld() const { return pressed[KEY_LEFTALT] || pressed[KEY_RIGHTALT]; }
    template<class HasAction>
    CapsResult key(unsigned code, bool down, bool blocked, HasAction hasAction) {
        if (code > KEY_MAX) return {};
        const bool repeated = down && pressed[code];
        pressed[code] = down;
        if (code == KEY_CAPSLOCK) {
            if (down && !repeated) { held = true; used = altHeld(); }
            if (!down) {
                const bool toggle = held && !used;
                held = false;
                return {.consume = true, .toggle = toggle, .action = {}};
            }
            return {.consume = true, .action = {}};
        }
        if (swallowed[code]) {
            if (!down) swallowed[code] = false;
            return {.consume = true, .action = {}};
        }
        if (!down || repeated) return {};
        if (held) used = true;
        // Compositor modifiers may be synthetic; only observed Alt presses authorize text.
        const bool alt = altHeld();
        if (!alt || blocked || pressed[KEY_LEFTCTRL] || pressed[KEY_RIGHTCTRL] ||
            pressed[KEY_LEFTSHIFT] || pressed[KEY_RIGHTSHIFT] ||
            pressed[KEY_LEFTMETA] || pressed[KEY_RIGHTMETA]) return {};
        const auto token = capsToken(code);
        if (token.empty()) return {};
        const auto id = std::string(held ? "alt-caps-" : "alt-") + token;
        if (!hasAction(id)) return {};
        swallowed[code] = true;
        return {.consume = true, .action = id};
    }
};
