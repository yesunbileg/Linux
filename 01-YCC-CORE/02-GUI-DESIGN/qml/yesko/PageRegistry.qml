pragma Singleton

import QtQuick

QtObject {
    function indexFor(id: string): int {
        return pages.findIndex(page => page.id === id);
    }

    readonly property list<var> pages: [
        { id: "input", label: "Input", icon: "keyboard", description: "Hotkeys, pointer and touchpad", category: "input" },
        { id: "macros", label: "Macros", icon: "automation", description: "Record and play action sequences", category: "input" },
        { id: "phone", label: "Phone", icon: "smartphone", description: "Five phone connection modes", category: "tools" },
        { id: "browser-scripts", label: "Browser Scripts", icon: "web", description: "Editable userscript reference cards", category: "tools" },
        { id: "anime-english", label: "Anime English", icon: "school", description: "Timeline-synced English learning overlay", category: "tools" },
        { id: "others", label: "Others", icon: "apps", description: "Additional YCC feature sources", category: "others" }
    ]

    readonly property list<var> commands: [
        { label: "Add hotkey", description: "Input", keywords: "shortcut snippet keyboard", pageId: "input" },
        { label: "Record macro", description: "Macros", keywords: "record playback action automation alt f9", pageId: "macros" },
        { label: "Open phone control", description: "Phone", keywords: "phone adb scrcpy otg wifi", pageId: "phone" }
    ]
}
