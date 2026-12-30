#pragma once

#include <linux/input-event-codes.h>
#include <xkbcommon/xkbcommon.h>

// A new XKB state has no key-down accounting. Copying an old depressed
// modifier mask into it cannot be undone by the next physical key release.
// Rebuild that accounting from the compositor's actual per-device pressed
// keys instead. Latched/locked modifiers and layout are restored separately.
template<class IsPressed>
xkb_mod_mask_t restoreHeldDepressed(xkb_state* state, xkb_mod_mask_t /*previous*/, IsPressed isPressed) {
    auto* map = xkb_state_get_keymap(state);
    const auto first = xkb_keymap_min_keycode(map);
    const auto last = xkb_keymap_max_keycode(map);
    for (unsigned code = 1; code <= KEY_MAX; ++code) {
        const auto key = code + 8;
        if (key >= first && key <= last && isPressed(code))
            xkb_state_update_key(state, key, XKB_KEY_DOWN);
    }
    return xkb_state_serialize_mods(state, XKB_STATE_MODS_DEPRESSED);
}
