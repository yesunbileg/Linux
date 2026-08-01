pragma Singleton

import QtQuick

QtObject {
    // Keep this list as the single navigation source. Backup & Recovery is a
    // separate group at the bottom so destructive recovery controls are never
    // mixed with day-to-day maintenance.
    readonly property list<var> pages: [
        { id: "home", label: "Home", icon: "space_dashboard", description: "System health and quick actions", category: "home" },
        { id: "input", label: "Input", icon: "keyboard", description: "Hotkeys and touchpad controls", category: "input" },
        { id: "media", label: "Media", icon: "lyrics", description: "Lyrics and YouTube downloads", category: "media" },
        { id: "power", label: "Power", icon: "battery_charging_full", description: "Battery charging modes and timer", category: "system" },
        { id: "network", label: "Network & Security", icon: "security", description: "Managed DNS and fallback", category: "system" },
        { id: "maintenance", label: "Maintenance", icon: "system_update", description: "Update, verify and diagnostics", category: "system" },
        { id: "tools", label: "Tools", icon: "construction", description: "Syncthing, AI and Zugeer Align", category: "tools" },
        { id: "backup", label: "Backup & Recovery", icon: "backup", description: "Create, inspect and restore snapshots", category: "backup" }
    ]
    readonly property list<var> commands: [
        { id: "power.safe", label: "Safe 80%", page: 3, dangerous: true },
        { id: "power.full", label: "Full 100%", page: 3, dangerous: true },
        { id: "network.dns", label: "Test DNS", page: 4, dangerous: false },
        { id: "media.download", label: "New download", page: 2, dangerous: false },
        { id: "backup.create", label: "Create backup", page: 7, dangerous: true }
    ]
}
