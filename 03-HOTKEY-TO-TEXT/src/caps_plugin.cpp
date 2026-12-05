#include <hyprland/src/plugins/PluginAPI.hpp>
#include <hyprland/src/managers/input/InputManager.hpp>
#if __has_include(<hyprland/src/managers/KeybindManager.hpp>)
#include <hyprland/src/managers/KeybindManager.hpp>
#include <hyprland/src/debug/HyprCtl.hpp>
#else
#include <hyprland/src/config/supplementary/executor/Executor.hpp>
#define YESKO_HYPRLAND_SOCKET1
#endif
#include <hyprland/src/managers/SessionLockManager.hpp>
#include <hyprland/src/managers/SeatManager.hpp>
#include <lua.hpp>
#include <unordered_map>
#include <stdexcept>
#include "caps_state.hpp"

static HANDLE handle;
static CapsState state;
static std::unordered_map<std::string, std::string> actions;
static CHyprSignalListener keyListener;
static std::string lastChord = "none";
struct ChangedKeyboard { WP<IKeyboard> keyboard; std::string original, applied; };
static std::vector<ChangedKeyboard> changed;

#ifdef YESKO_HYPRLAND_SOCKET1
using HyprCtlCommand = IPC::Socket1::SCommand;
static constexpr auto blockedModifiers = Input::HL_MODIFIER_CTRL | Input::HL_MODIFIER_SHIFT | Input::HL_MODIFIER_META;
#else
using HyprCtlCommand = SHyprCtlCommand;
static constexpr auto blockedModifiers = HL_MODIFIER_CTRL | HL_MODIFIER_SHIFT | HL_MODIFIER_META;
#endif
static SP<HyprCtlCommand> statusCommand;
static SP<HyprCtlCommand> debugCommand;

static void restoreKeymaps() {
    for (auto& item : changed) {
        auto keyboard = item.keyboard.lock();
        if (!keyboard || keyboard->m_currentRules.options != item.applied) continue;
        const auto mods = keyboard->m_modifiersState;
        auto rules = keyboard->m_currentRules;
        rules.options = item.original;
        keyboard->setKeymap(rules);
        keyboard->updateModifiers(mods.depressed, mods.latched, mods.locked, mods.group);
    }
    changed.clear();
}

static void prepareKeymaps() {
    if (actions.empty()) return;
    for (const auto& keyboard : g_pInputManager->m_keyboards) {
        if (keyboard->isVirtual() || keyboard->m_keymapOverridden) continue;
        bool prepared = false;
        for (const auto& item : changed)
            if (item.keyboard.lock() == keyboard && keyboard->m_currentRules.options == item.applied) prepared = true;
        if (prepared) continue;
        const auto mods = keyboard->m_modifiersState;
        auto rules = keyboard->m_currentRules;
        const auto original = rules.options;
        rules.options += (rules.options.empty() ? "" : ",") + std::string("caps:none");
        changed.push_back({keyboard, original, rules.options});
        keyboard->setKeymap(rules);
        keyboard->updateModifiers(mods.depressed, mods.latched, mods.locked, mods.group);
    }
}

static void toggleCaps() {
    // Set one shared target so multiple keyboards cannot disagree about the lock.
    bool target = true;
    // The list starts with ACPI/video-button devices. Their stale lock state
    // must never decide the user's toggle; use the seat's active keyboard.
    if (const auto keyboard = g_pSeatManager->m_keyboard.lock(); keyboard && keyboard->m_xkbKeymap) {
        const auto index = xkb_keymap_mod_get_index(keyboard->m_xkbKeymap, XKB_MOD_NAME_CAPS);
        if (index != XKB_MOD_INVALID) target = !(keyboard->m_modifiersState.locked & (1u << index));
    }
    for (const auto& keyboard : g_pInputManager->m_keyboards) {
        if (keyboard->isVirtual() || !keyboard->m_xkbKeymap) continue;
        const auto index = xkb_keymap_mod_get_index(keyboard->m_xkbKeymap, XKB_MOD_NAME_CAPS);
        if (index == XKB_MOD_INVALID) continue;
        const auto mods = keyboard->m_modifiersState;
        const auto bit = 1u << index;
        keyboard->updateModifiers(mods.depressed, mods.latched, target ? mods.locked | bit : mods.locked & ~bit, mods.group);
    }
}

static int configure(lua_State* L) {
    luaL_checktype(L, 1, LUA_TTABLE);
    std::unordered_map<std::string, std::string> next;
    lua_pushnil(L);
    while (lua_next(L, 1)) {
        if (!lua_isstring(L, -2) || !lua_isstring(L, -1)) return luaL_error(L, "Caps mapping must contain string IDs and commands");
        const std::string id = lua_tostring(L, -2);
        const auto token = id.starts_with("alt-caps-") ? id.substr(9) : id.starts_with("alt-") ? id.substr(4) : "";
        if (token.size() != 1 || !((token[0] >= 'a' && token[0] <= 'z') || (token[0] >= '0' && token[0] <= '9')))
            return luaL_error(L, "Invalid Caps text ID");
        next.emplace(id, lua_tostring(L, -1));
        lua_pop(L, 1);
    }
    restoreKeymaps();
    actions = std::move(next);
    state = {};
    prepareKeymaps();
    return 0;
}

APICALL EXPORT std::string PLUGIN_API_VERSION() { return HYPRLAND_API_VERSION; }
APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE pluginHandle) {
    handle = pluginHandle;
    if (HyprlandAPI::getHyprlandVersion(handle).hash != GIT_COMMIT_HASH)
        throw std::runtime_error("Caps text plugin needs rebuilding for this Hyprland version");
    if (!HyprlandAPI::addLuaFunction(handle, "yesko_text", "configure", configure))
        throw std::runtime_error("Could not register Caps text configuration");
    keyListener = Event::bus()->m_events.input.keyboard.key.listen([](const IKeyboard::SKeyEvent& key, Event::SCallbackInfo& info) {
        if (actions.empty()) return;
        const bool alreadyCancelled = info.cancelled;
        const bool down = key.state == WL_KEYBOARD_KEY_STATE_PRESSED;
        // A cancelled press belongs to another handler; always observe releases
        // so its modifier/key state cannot remain stuck in this engine.
        if (alreadyCancelled && down) return;
        if (key.keycode == KEY_CAPSLOCK && key.state == WL_KEYBOARD_KEY_STATE_PRESSED) prepareKeymaps(); // also prepares hotplugged keyboards
        const auto mods = g_pInputManager->getModsFromAllKBs();
        const bool blocked = alreadyCancelled || g_pSessionLockManager->isSessionLocked() ||
            (mods & blockedModifiers);
        const auto result = state.key(key.keycode, down, blocked,
                                      [](const std::string& id) { return actions.contains(id); });
        if (!result.action.empty() || key.keycode == KEY_LEFTALT || key.keycode == KEY_RIGHTALT || key.keycode == KEY_CAPSLOCK)
            lastChord = "key=" + std::to_string(key.keycode) + " down=" + std::to_string(down) +
                        " mods=" + std::to_string(static_cast<unsigned>(mods)) + " physical_alt=" + std::to_string(state.altHeld()) +
                        " caps_held=" + std::to_string(state.capsHeld()) +
                        " cancelled=" + std::to_string(alreadyCancelled) +
                        " blocked=" + std::to_string(blocked) + " consume=" + std::to_string(result.consume) + " action=" + result.action;
        if (alreadyCancelled) return;
        if (result.consume) info.cancelled = true;
        if (result.toggle) toggleCaps();
        if (!result.action.empty()) {
            const auto& command = actions.at(result.action);
#ifdef YESKO_HYPRLAND_SOCKET1
            Config::Supplementary::executor()->spawn(command);
#else
            g_pKeybindManager->m_dispatchers.at("exec")(command);
#endif
        }
    });
#ifdef YESKO_HYPRLAND_SOCKET1
    statusCommand = HyprlandAPI::registerHyprCtlCommand(handle, HyprCtlCommand{
        .name = "yesko-caps-status",
        .handler = [](const IPC::Socket1::SRequest&) { return "ready mappings=" + std::to_string(actions.size()); }});
    debugCommand = HyprlandAPI::registerHyprCtlCommand(handle, HyprCtlCommand{
        .name = "yesko-caps-debug",
        .handler = [](const IPC::Socket1::SRequest&) { return lastChord; }});
#else
    statusCommand = HyprlandAPI::registerHyprCtlCommand(handle, HyprCtlCommand{
        .name = "yesko-caps-status", .exact = true,
        .fn = [](eHyprCtlOutputFormat, std::string) { return "ready mappings=" + std::to_string(actions.size()); }});
    debugCommand = HyprlandAPI::registerHyprCtlCommand(handle, HyprCtlCommand{
        .name = "yesko-caps-debug", .exact = true,
        .fn = [](eHyprCtlOutputFormat, std::string) { return lastChord; }});
#endif
    return {"yesko-caps-text", "Caps tap lock; physical Alt/Alt+Caps chords", "YESKO", "1.0"};
}
APICALL EXPORT void PLUGIN_EXIT() {
    keyListener.reset();
    restoreKeymaps();
    actions.clear();
}
