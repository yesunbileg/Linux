pragma Singleton

import QtQuick

QtObject {
    function indexFor(id: string): int {
        return pages.findIndex(page => page.id === id);
    }

    readonly property list<var> pages: [
        { id: "input", label: "Input", icon: "keyboard", description: "Hotkeys, pointer and touchpad", category: "input" },
        { id: "macros", label: "Macros", icon: "automation", description: "Run saved combos", category: "input" },
        { id: "phone", label: "Phone", icon: "smartphone", description: "USB and Wi-Fi phone control", category: "tools" },
        { id: "insomnia", label: "Insomnia", icon: "visibility", description: "Timed awake sessions for focused work", category: "tools" },
        { id: "browser-scripts", label: "Browser Scripts", icon: "web", description: "Editable userscript reference cards", category: "tools" },
        { id: "anime-english", label: "Anime English", icon: "school", description: "Timeline-synced English learning overlay", category: "tools" },
        { id: "others", label: "Others", icon: "apps", description: "Additional YCC feature sources", category: "others" }
    ]

    readonly property list<var> commands: [
        { label: "Add hotkey", description: "Input", keywords: "shortcut snippet keyboard", pageId: "input" },
        { label: "Combos", description: "Macros", keywords: "combo action automation alt caps numbers", pageId: "macros" },
        { label: "Open phone control", description: "Phone", keywords: "phone adb scrcpy usb wifi pairing", pageId: "phone" },
        { label: "Start an awake session", description: "Insomnia", keywords: "awake prevent sleep idle timer", pageId: "insomnia" }
    ]
}
