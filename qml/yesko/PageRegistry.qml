pragma Singleton

import QtQuick

QtObject {
    function indexFor(id: string): int {
        return pages.findIndex(page => page.id === id);
    }

    readonly property list<var> pages: [
        { id: "media", label: "Media", icon: "download", description: "Download video and audio", category: "media" },
        { id: "input", label: "Input", icon: "keyboard", description: "Hotkeys, pointer and touchpad", category: "input" },
        { id: "hotkey_notes", label: "Hotkeys", icon: "sticky_note_2", description: "Personal shortcut notes", category: "input" },
        { id: "power", label: "Power", icon: "battery_charging_full", description: "Battery charging policy", category: "system" },
        { id: "dns", label: "DNS Protection", icon: "security", description: "Protected DNS and recovery", category: "system" },
        { id: "syncthing", label: "Syncthing", icon: "sync", description: "Local file synchronization", category: "syncthing" },
        { id: "screen_text", label: "Screen to Text", icon: "text_snippet", description: "Copy text from a screen region", category: "tools" },
        { id: "repository", label: "Commits", icon: "commit", description: "Commit and push YESKO changes", category: "repository" },
        { id: "others", label: "Others", icon: "apps", description: "Additional YCC feature sources", category: "others" }
    ]

    readonly property list<var> commands: [
        { label: "New download", description: "Media", keywords: "download video youtube audio", pageId: "media" },
        { label: "Add hotkey", description: "Input", keywords: "shortcut snippet keyboard", pageId: "input" },
        { label: "Hotkeys list", description: "Notes", keywords: "shortcut note personal list", pageId: "hotkey_notes" },
        { label: "Safe 80%", description: "Power", keywords: "battery protect charging", pageId: "power" },
        { label: "Test DNS", description: "DNS Protection", keywords: "network resolver check", pageId: "dns" },
        { label: "Open Syncthing", description: "Syncthing", keywords: "sync web interface", pageId: "syncthing" },
        { label: "Commit changes", description: "Commits", keywords: "git github commit push history", pageId: "repository" },
        { label: "Screen to Text", description: "OCR", keywords: "ocr screenshot copy clipboard text", pageId: "screen_text" }
    ]
}
