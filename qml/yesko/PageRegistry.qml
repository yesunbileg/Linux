pragma Singleton

import QtQuick

QtObject {
    readonly property list<var> pages: [
        { label: "Overview", icon: "space_dashboard", description: "Health, modules and backups", category: "home" },
        { label: "Hotkeys & Clipboard", icon: "keyboard", description: "Bindings, snippets and probes", category: "input" },
        { label: "Touchpad", icon: "touch_app", description: "Gestures, mapping and calibration", category: "input" },
        { label: "Media & Lyrics", icon: "lyrics", description: "Floating lyrics and local library", category: "media" },
        { label: "Downloads", icon: "download", description: "Video, audio and subtitles", category: "media" },
        { label: "Battery", icon: "battery_charging_full", description: "Charge limits and protection", category: "system" },
        { label: "Network & Security", icon: "security", description: "DNS policy and sudo timeout", category: "system" },
        { label: "Caelestia & Updates", icon: "system_update", description: "Versions, backups and rollback", category: "system" },
        { label: "Tools", icon: "construction", description: "Align, Syncthing, AI and checklist", category: "tools" },
        { label: "System Health", icon: "health_and_safety", description: "Full and component diagnostics", category: "tools" }
    ]
}
