pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

QtObject {
    readonly property string projectRoot: Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/01-YCC-CORE/03-CONTROL-BACKEND")
    readonly property string dataPath: projectRoot + "/data/browser-scripts.json"

    readonly property list<var> defaults: [
        {
            key: "subtitle-copy",
            icon: "subtitles",
            title: "Universal Subtitle Copy",
            trigger: "Ctrl+C",
            summary: "Copy the currently visible browser subtitle",
            details: "Copies the currently visible subtitle when no normal page text is selected and the cursor is not inside an editable field.",
            fileName: "YESKO-Universal-Subtitle-Copy-Ctrl-C.user.js"
        },
        {
            key: "yt-dlp-builder",
            icon: "download",
            title: "yt-dlp Command Builder",
            trigger: "Ctrl+Shift+A",
            summary: "Build an audio or video download command",
            details: "Opens a compact audio/video, quality, thumbnail, and playlist chooser. Confirming copies the generated yt-dlp command for pasting into a terminal and choosing a destination folder.",
            fileName: "YESKO-yt-dlp-Command-Builder-v2.3.0.user.js"
        },
        {
            key: "chatgpt-exporter",
            icon: "archive",
            title: "ChatGPT Exporter",
            trigger: "ChatGPT Export button",
            summary: "Export and back up ChatGPT conversations",
            details: "Adds ChatGPT conversation export controls for formats including Markdown, HTML, PNG, and JSON.",
            fileName: "YESKO-ChatGPT-Exporter-v2.35.1.user.js"
        }
    ]

    function normalized(value: var): var {
        const entries = Array.isArray(value) ? value : (Array.isArray(value?.scripts) ? value.scripts : []);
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
                trigger: String(saved.trigger ?? defaultCard.trigger).trim() || defaultCard.trigger,
                summary: String(saved.summary ?? defaultCard.summary).trim() || defaultCard.summary,
                details: String(saved.details ?? defaultCard.details).trim() || defaultCard.details,
                fileName: defaultCard.fileName,
            };
        });
    }

    function defaultFor(key: string): var {
        return defaults.find(card => card.key === key) ?? defaults[0];
    }
}
