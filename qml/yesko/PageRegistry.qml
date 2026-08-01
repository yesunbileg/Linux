pragma Singleton

import QtQuick

QtObject {
    readonly property list<var> pages: [
        { pageId: "home", module: "overview", label: "Home", icon: "space_dashboard", description: "Problems, quick actions and maintenance" },
        { pageId: "input", module: "hotkeys", label: "Input", icon: "keyboard", description: "Hotkeys, snippets, touchpad and calibration" },
        { pageId: "media", module: "media", label: "Media", icon: "lyrics", description: "Lyrics, downloads, video URL and save folder" },
        { pageId: "power", module: "battery", label: "Power", icon: "battery_charging_full", description: "Safe 80%, Full 100%, Auto 100 → 80 charging modes" },
        { pageId: "network", module: "network", label: "Network & Security", icon: "security", description: "DNS test, managed DNS and sudo timeout" },
        { pageId: "maintenance", module: "updates", label: "Maintenance", icon: "system_update", description: "Update Caelestia, backup, rollback and diagnostics" },
        { pageId: "tools", module: "tools", label: "Tools", icon: "construction", description: "Zugeer Align, Syncthing and AI tools" }
    ]
}
