pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

QtObject {
    readonly property string projectRoot: Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/01-YCC-CORE/03-CONTROL-BACKEND")
    readonly property string dataPath: projectRoot + "/data/other-features.json"

    readonly property list<var> defaults: [
        {
            key: "calculator",
            icon: "calculate",
            title: "Calculator",
            summary: "Super+Calculator opens the native Standard Calculator",
            folder: "08-CALCULATOR",
            details: "This feature is documented here for visibility. Press Super plus the dedicated keyboard Calculator key to open it; the key alone opens YCC. This card has no GUI launch button or execution control."
        },
        {
            key: "screen-to-text",
            icon: "text_snippet",
            title: "Screen to Text",
            summary: "Copy recognized text from a selected screen region",
            folder: "02-SCREEN-TO-TEXT",
            details: "This feature is documented here for visibility. OCR capture remains available from Input and the dedicated keyboard shortcut Super+Shift+T; the stationary four-finger tap can be assigned to any supported shortcut from Input."
        },
        {
            key: "touchpad-gestures",
            icon: "gesture",
            title: "Touchpad Gestures",
            summary: "Native workspace gestures plus configurable four-finger tap",
            folder: "04-TOUCHPAD-GESTURES",
            details: "3-finger up reopens the last closed special workspace when it still has windows; 3-finger down toggles special workspace. 4-finger horizontal swipes switch workspaces, 4-finger down locks the session, and a stationary 4-finger tap opens Screen to Text."
        },
        {
            key: "wallpaper-control",
            icon: "wallpaper",
            title: "Wallpaper Control",
            summary: "Update-safe wallpaper navigation and local override",
            folder: "07-WALLPAPER-CONTROL",
            details: "This feature documents the local wallpaper scroll and update-safe patch behavior; it has no launch button here."
        },
        {
            key: "thunar",
            icon: "folder",
            title: "Thunar",
            summary: "Thunar custom actions, hotkeys, plugins and file-manager enhancements",
            folder: "12-THUNAR",
            details: "YCC-managed Thunar integrations and enhancements. Current feature: Ctrl+Shift+C copies selected item paths; with no selection it copies the current folder path. This card is informational only and has no GUI button or toggle."
        },
        {
            key: "y-editor",
            icon: "edit_square",
            title: "Y Editor",
            summary: "Choose the YESKO screenshot editor or standard Swappy",
            folder: "14-Y-EDITOR",
            details: "When enabled, programs that open swappy are routed to the locally modified Y Editor. When disabled, the system /usr/bin/swappy opens instead. Existing screenshot hotkeys do not change."
        },
        {
            key: "power",
            icon: "battery_charging_full",
            title: "Power",
            summary: "Choose the battery charging policy",
            folder: "06-BATTERY-CONTROL",
            details: "Choose Safe 80%, Full 100%, or Auto 100 to 80. The selected charging policy is applied through the battery backend."
        },
        {
            key: "nextdns",
            icon: "security",
            title: "NextDNS",
            summary: "Turn protected DNS on or off",
            folder: "01-YCC-CORE/05-SYSTEM-DOCTOR/06-DNS-NETWORK-CONTROL",
            details: "The toggle enables encrypted NextDNS through systemd-resolved or returns to the normal system DNS configuration."
        },
        {
            key: "syncthing",
            icon: "sync",
            title: "Syncthing",
            summary: "Open the local synchronization interface",
            folder: "01-YCC-CORE/03-CONTROL-BACKEND",
            details: "Open starts the user Syncthing service when needed and launches its local Web interface."
        }
    ]

    function normalized(value: var): var {
        const entries = Array.isArray(value) ? value : (Array.isArray(value?.features) ? value.features : []);
        const overrides = {};
        for (const entry of entries) {
            const key = String(entry?.key ?? "").trim();
            if (key.length)
                overrides[key] = entry;
        }
        return defaults.map(defaultCard => {
            const saved = overrides[defaultCard.key];
            if (!saved)
                return defaultCard;
            return {
                key: defaultCard.key,
                icon: defaultCard.icon,
                title: String(saved.title ?? defaultCard.title).trim() || defaultCard.title,
                summary: String(saved.summary ?? defaultCard.summary).trim() || defaultCard.summary,
                folder: String(saved.folder ?? defaultCard.folder).trim() || defaultCard.folder,
                details: String(saved.details ?? defaultCard.details).trim() || defaultCard.details,
            };
        });
    }

    function defaultFor(key: string): var {
        return defaults.find(card => card.key === key) ?? defaults[0];
    }
}
