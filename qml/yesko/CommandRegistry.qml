pragma Singleton

import QtQuick

QtObject {
    readonly property list<var> commands: [
        { label: "Home", description: "System health and quick actions", keywords: "overview status health", icon: "space_dashboard", page: "home", pageIndex: 0, behavior: "navigate" },
        { label: "Input", description: "Hotkeys, snippets and touchpad", keywords: "keyboard shortcut gesture pointer", icon: "keyboard", page: "input", pageIndex: 1, behavior: "navigate" },
        { label: "Media", description: "Lyrics and downloads", keywords: "video audio playlist subtitle", icon: "lyrics", page: "media", pageIndex: 2, behavior: "navigate" },
        { label: "Power", description: "Battery charge modes", keywords: "battery charge 80 100 auto safe", icon: "battery_charging_full", page: "power", pageIndex: 3, behavior: "navigate" },
        { label: "Network & Security", description: "DNS and sudo policy", keywords: "dns security sudo timeout lock", icon: "security", page: "network", pageIndex: 4, behavior: "navigate" },
        { label: "Maintenance", description: "Update, backup, rollback and diagnostics", keywords: "update backup restore rollback health", icon: "system_update", page: "maintenance", pageIndex: 5, behavior: "navigate" },
        { label: "Tools", description: "Align and launch tools", keywords: "codex claude gemini syncthing align", icon: "construction", page: "tools", pageIndex: 6, behavior: "navigate" },

        { label: "Safe 80% battery", description: "Open Power and review the protected 80% mode", keywords: "80 safe protect battery", icon: "battery_5_bar", page: "power", pageIndex: 3, behavior: "navigate", dangerous: true },
        { label: "Full 100% battery", description: "Open Power and review full charge mode", keywords: "100 full battery", icon: "battery_full", page: "power", pageIndex: 3, behavior: "navigate", dangerous: true },
        { label: "Auto 100 → 80", description: "Open Power and review automatic protection", keywords: "auto battery 100 80", icon: "battery_charging_full", page: "power", pageIndex: 3, behavior: "navigate", dangerous: true },
        { label: "Lock sudo now", description: "End the current administrator authentication cache", keywords: "sudo lock security", icon: "lock", page: "network", pageIndex: 4, behavior: "action", module: "network", action: "sudo_lock", dangerous: false },
        { label: "Test DNS", description: "Open Network & Security to test DNS", keywords: "dns check internet", icon: "fact_check", page: "network", pageIndex: 4, behavior: "navigate" },
        { label: "Enable managed DNS", description: "Open the protected DNS confirmation flow", keywords: "dns on enable protected", icon: "dns", page: "network", pageIndex: 4, behavior: "navigate", dangerous: true },
        { label: "New download", description: "Open the Media download composer", keywords: "download video audio playlist", icon: "download", page: "media", pageIndex: 2, behavior: "navigate" },
        { label: "Create backup", description: "Open Maintenance backup controls", keywords: "backup snapshot", icon: "backup", page: "maintenance", pageIndex: 5, behavior: "navigate" },
        { label: "Run diagnostics", description: "Run the safe system diagnostics task", keywords: "health doctor test diagnostics", icon: "health_and_safety", page: "maintenance", pageIndex: 5, behavior: "task", module: "health", action: "full", dangerous: false },
        { label: "Open Codex", description: "Launch the installed Codex tool", keywords: "ai terminal codex", icon: "terminal", page: "tools", pageIndex: 6, behavior: "action", module: "tools", action: "ai_codex", dangerous: false },
        { label: "Open Claude", description: "Launch the installed Claude tool", keywords: "ai terminal claude", icon: "auto_awesome", page: "tools", pageIndex: 6, behavior: "action", module: "tools", action: "ai_claude", dangerous: false },
        { label: "Open Gemini", description: "Launch the installed Gemini tool", keywords: "ai terminal gemini", icon: "diamond", page: "tools", pageIndex: 6, behavior: "action", module: "tools", action: "ai_gemini", dangerous: false },
        { label: "Open Syncthing", description: "Open the local Syncthing interface", keywords: "sync files syncthing", icon: "sync", page: "tools", pageIndex: 6, behavior: "action", module: "tools", action: "syncthing", dangerous: false }
    ]
}
