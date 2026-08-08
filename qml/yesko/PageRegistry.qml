pragma Singleton

import QtQuick

QtObject {
    readonly property list<var> pages: [
        { label: "Home", icon: "space_dashboard", description: "Problems, quick actions and maintenance", category: "home" },
        { label: "Input", icon: "keyboard", description: "Hotkeys, snippets, touchpad and calibration", category: "input" },
        { label: "Media", icon: "lyrics", description: "Lyrics, downloads, video URL and save folder", category: "media" },
        { label: "Power", icon: "battery_charging_full", description: "Safe 80%, Full 100%, Auto 100 → 80 charging modes", category: "system" },
        { label: "Network & Security", icon: "security", description: "DNS test, managed DNS and fallback recovery", category: "system" },
        { label: "Maintenance", icon: "system_update", description: "Update Caelestia, backup, rollback and diagnostics", category: "system" },
        { label: "Tools", icon: "construction", description: "Zugeer Align and AI tools", category: "tools" },
        { label: "Syncthing", icon: "sync", description: "Sync service, folders, devices and Web UI", category: "syncthing" },
        { label: "Other", icon: "edit", description: "Screenshot editor, annotations and small utilities", category: "other" },
        { label: "Backup & Recovery", icon: "backup", description: "Create, inspect and restore configuration backups", category: "backup" }
    ]

    readonly property list<var> commands: [
        { label: "Safe 80%", description: "Power · battery protection", keywords: "80 battery safe", page: 3 },
        { label: "Test DNS", description: "Network & Security · resolver test", keywords: "dns network test", page: 4 },
        { label: "New download", description: "Media · YouTube downloader", keywords: "download video youtube media", page: 2 },
        { label: "Create backup", description: "Backup & Recovery · configuration snapshot", keywords: "backup recovery snapshot restore", page: 9 }
    ]
}
