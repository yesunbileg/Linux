#include "../src/caps_state.hpp"
#include <cassert>
#include <iostream>
int main() {
    CapsState state;
    auto known = [](const std::string& id) { return id == "alt-a" || id == "alt-caps-a" || id == "alt-1" || id == "alt-caps-1"; };
    auto key = [&](unsigned code, bool down, bool blocked = false) { return state.key(code, down, blocked, known); };
    assert(key(KEY_CAPSLOCK, true).consume);
    assert(key(KEY_CAPSLOCK, false).toggle);
    assert(!key(KEY_CAPSLOCK, false).toggle);
    key(KEY_CAPSLOCK, true);
    assert(key(KEY_A, true).action.empty()); // Caps without physical Alt never executes code.
    key(KEY_A, false);
    assert(!key(KEY_CAPSLOCK, false).toggle);
    key(KEY_LEFTALT, true);
    assert(key(KEY_A, true).action == "alt-a");
    assert(key(KEY_A, true).action.empty());
    assert(key(KEY_A, false).consume);
    key(KEY_CAPSLOCK, true);
    assert(key(KEY_A, true).action == "alt-caps-a");
    assert(!key(KEY_CAPSLOCK, false).toggle);
    assert(key(KEY_A, false).consume); // release pairing survives Caps release order.
    for (auto modifier : {KEY_LEFTCTRL, KEY_LEFTSHIFT, KEY_LEFTMETA}) {
        key(modifier, true);
        assert(key(KEY_A, true).action.empty());
        key(KEY_A, false); key(modifier, false);
    }
    assert(key(KEY_A, true, true).action.empty()); // lockscreen/cancelled input.
    key(KEY_A, false);
    assert(!key(KEY_B, true).consume); // unassigned key passes through.
    key(KEY_B, false);
    for (auto digit : {KEY_1, KEY_KP1}) {
        assert(key(digit, true).action == "alt-1");
        assert(key(digit, false).consume);
        key(KEY_CAPSLOCK, true);
        assert(key(digit, true).action == "alt-caps-1");
        key(digit, false); assert(!key(KEY_CAPSLOCK, false).toggle);
    }
    key(KEY_LEFTALT, false);
    assert(key(KEY_A, true).action.empty());
    assert(capsToken(KEY_KP0) == "0" && capsToken(KEY_0) == "0" && capsToken(KEY_F1).empty());
    std::cout << "PASS: physical Alt/Caps, keypad, repeats, releases and blocked input\n";
}
