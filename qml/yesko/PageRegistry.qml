pragma Singleton

import QtQuick

QtObject {
    readonly property list<var> pages: [
        { label: "Home", icon: "space_dashboard", description: "Problems, quick actions and maintenance", category: "home" },
        { label: "Input", icon: "keyboard", description: "Hotkeys, snippets, touchpad and calibration", category: "input" },
        { label: "Media", icon: "lyrics", description: "Lyrics, downloads, video URL and save folder", category: "media" },
        { label: "Power", icon: "battery_charging_full", description: "Safe 80%, Full 100%, Auto 100 → 80 charging modes", category: "system" },
        { label: "Network & Security", icon: "security", description: "DNS test, managed DNS and sudo timeout", category: "system" },
        { label: "Maintenance", icon: "system_update", description: "Update Caelestia, backup, rollback and diagnostics", category: "system" },
        { label: "Tools", icon: "construction", description: "Zugeer Align, Syncthing and AI tools", category: "tools" },
        { label: "Other", icon: "edit", description: "Screenshot editor, annotations and small utilities", category: "other" }
    ]
}
