pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.modules.yesko.components
import qs.services

PageBase {
    id: root

    required property var backend
    title: "Others"
    property int sectionIndex: 0
    property string featuresError: ""
    readonly property string projectRoot: Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/04-CONTROL-BACKEND")
    readonly property string featureDataPath: root.projectRoot + "/data/other-features.json"
    readonly property var defaultFeatures: [
        {
            key: "calculator",
            icon: "calculate",
            title: "Calculator",
            summary: "Keyboard Calculator key opens the native Standard Calculator",
            folder: "15-CALCULATOR",
            details: "This feature is documented here for visibility. Press the dedicated keyboard Calculator key to open it; this card has no GUI launch button or execution control."
        },
        {
            key: "screen-to-text",
            icon: "text_snippet",
            title: "Screen to Text",
            summary: "Copy recognized text from a selected screen region",
            folder: "03-SCREEN-TO-TEXT",
            details: "This feature is documented here for visibility. OCR capture remains available from Input and the dedicated keyboard shortcut."
        },
        {
            key: "touchpad-gestures",
            icon: "gesture",
            title: "Touchpad Gestures",
            summary: "Native Caelestia/Hyprland workspace gestures",
            folder: "CAELESTIA / HYPRLAND",
            details: "3-finger up reopens the last closed special workspace when it still has windows; 3-finger down toggles special workspace. 4-finger horizontal swipes switch workspaces, and 4-finger down locks the session."
        },
        {
            key: "system-doctor",
            icon: "health_and_safety",
            title: "System Doctor",
            summary: "Audit YESKO and host integration health",
            folder: "11-SYSTEM-DOCTOR",
            details: "This feature provides read-only diagnostics for the system, YESKO integrations, and runtime dependencies."
        },
        {
            key: "wallpaper-control",
            icon: "wallpaper",
            title: "Wallpaper Control",
            summary: "Update-safe wallpaper navigation and local override",
            folder: "14-WALLPAPER-CONTROL",
            details: "This feature documents the local wallpaper scroll and update-safe patch behavior; it has no launch button here."
        }
    ]
    property var featureCards: root.defaultFeatures.slice()

    function normalizedFeatures(value: var): var {
        const entries = Array.isArray(value) ? value : (Array.isArray(value?.features) ? value.features : []);
        const overrides = {};
        for (const entry of entries) {
            const key = String(entry?.key ?? "").trim();
            if (key.length)
                overrides[key] = entry;
        }
        return root.defaultFeatures.map(defaultCard => {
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

    function loadFeatures(raw: string): void {
        try {
            root.featureCards = root.normalizedFeatures(JSON.parse(raw || "[]"));
            root.featuresError = "";
        } catch (error) {
            root.featureCards = root.defaultFeatures.slice();
            root.featuresError = "Saved feature cards could not be read; defaults are shown.";
        }
    }

    function saveFeature(index: int, value: var): void {
        if (index < 0 || index >= root.featureCards.length)
            return;
        const current = root.featureCards[index];
        const next = root.featureCards.slice();
        next[index] = {
            key: current.key,
            icon: current.icon,
            title: String(value.title).trim(),
            summary: String(value.summary).trim(),
            folder: String(value.folder).trim(),
            details: String(value.details).trim(),
        };
        root.featureCards = next;
        root.featuresError = "";
        featureFile.setText(JSON.stringify({ version: 1, features: next }, null, 2) + "\n");
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            visible: false
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            Layout.preferredHeight: 0
            Layout.minimumHeight: 0

            FileView {
                id: featureFile
                path: root.featureDataPath
                preload: true
                atomicWrites: true
                blockWrites: true
                printErrors: false
                onLoaded: root.loadFeatures(text())
                onLoadFailed: root.loadFeatures("[]")
                onSaveFailed: root.featuresError = "Feature card changes could not be saved."
            }
        }

        SectionHeader { first: true; text: "Others" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: sectionSelector.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: sectionSelector
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small

                TextButton {
                    Layout.fillWidth: true
                    text: "Features"
                    type: root.sectionIndex === 0 ? TextButton.Filled : TextButton.Tonal
                    Accessible.role: Accessible.PageTab
                    Accessible.name: "Others feature information"
                    onClicked: root.sectionIndex = 0
                }

                TextButton {
                    Layout.fillWidth: true
                    text: "Hotkeys"
                    type: root.sectionIndex === 1 ? TextButton.Filled : TextButton.Tonal
                    Accessible.role: Accessible.PageTab
                    Accessible.name: "Saved personal hotkeys"
                    onClicked: root.sectionIndex = 1
                }
            }
        }

        Loader {
            id: sectionLoader
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            sourceComponent: root.sectionIndex === 0 ? root.featureSection : root.hotkeysSection
        }
    }

    property Component featureSection: Component {
        ColumnLayout {
            width: sectionLoader.width
            spacing: Tokens.spacing.extraSmall / 2

            SectionHeader { first: true; text: "Feature information" }

            StyledText {
                visible: root.featuresError.length > 0
                Layout.fillWidth: true
                text: root.featuresError
                color: Colours.palette.m3error
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }

            Repeater {
                model: root.featureCards
                delegate: FeatureInfoCard {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    cardIndex: index
                    first: index === 0
                    last: index === root.featureCards.length - 1
                    card: modelData
                    onSaveRequested: function(value) { root.saveFeature(index, value); }
                }
            }
        }
    }

    property Component hotkeysSection: Component {
        HotkeysSection {
            width: sectionLoader.width
            backend: root.backend
        }
    }

    Component.onCompleted: {
        if (featureFile.loaded && featureFile.text().length)
            root.loadFeatures(featureFile.text());
    }
}
