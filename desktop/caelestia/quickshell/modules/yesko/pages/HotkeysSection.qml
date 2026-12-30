pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.modules.yesko.components

Item {
    id: root

    required property var backend
    required property var nState
    implicitWidth: 480
    implicitHeight: notesLayout.implicitHeight

    property var notes: []
    property string notesError: ""
    readonly property string projectRoot: Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/01-YESKO-CORE/03-CONTROL-BACKEND")

    function validNotes(value: var): var {
        const entries = Array.isArray(value) ? value : (Array.isArray(value?.notes) ? value.notes : []);
        return entries.filter(note => note && String(note.shortcut ?? "").trim().length && String(note.note ?? "").trim().length)
            .map(note => ({ shortcut: String(note.shortcut).trim(), note: String(note.note).trim() }));
    }

    function loadNotes(raw: string): void {
        try {
            const loaded = root.validNotes(JSON.parse(raw || "[]"));
            // A stale/empty runtime file must not hide notes retained by the
            // legacy preferences store after an overlay rollback.
            const legacy = root.validNotes(JSON.parse(legacyPreferences.notesJson || "[]"));
            root.notes = loaded.length ? loaded : legacy;
            root.notesError = "";
        } catch (error) {
            try {
                root.notes = root.validNotes(JSON.parse(legacyPreferences.notesJson || "[]"));
                root.notesError = root.notes.length ? "" : "Saved hotkey notes could not be read.";
            } catch (legacyError) {
                root.notes = [];
                root.notesError = "Saved hotkey notes could not be read.";
            }
        }
    }

    function openNote(index: int): void {
        if (index < 0 || index >= root.notes.length)
            return;
        OtherHotkeyStore.selectedIndex = index;
        root.nState.openSubPage(OtherFeatureCatalog.defaults.length + 1);
    }

    function createNote(): void {
        OtherHotkeyStore.selectedIndex = -1;
        root.nState.openSubPage(OtherFeatureCatalog.defaults.length + 1);
    }

    ColumnLayout {
        id: notesLayout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        width: root.width
        spacing: Tokens.spacing.extraSmall / 2

        PersistentProperties {
            id: legacyPreferences
            property string notesJson: "[]"
            reloadableId: "yesko-hotkey-notes"
        }

        FileView {
            id: notesFile
            path: OtherHotkeyStore.dataPath
            preload: true
            atomicWrites: true
            blockWrites: true
            watchChanges: true
            printErrors: false
            onLoaded: root.loadNotes(text())
            onFileChanged: root.loadNotes(text())
            onLoadFailed: {
                // Migrate notes that were created before durable storage was
                // introduced. A missing file is a normal first-run state.
                root.loadNotes(legacyPreferences.notesJson || "[]");
            }
            onSaveFailed: root.notesError = "Hotkey notes could not be saved.";
        }

        SectionHeader { first: true; text: "Hotkeys list" }

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.small

            StyledText {
                Layout.fillWidth: true
                text: "Saved notes"
                font: Tokens.font.title.small
            }

            TextButton {
                text: "Add note"
                type: TextButton.Filled
                onClicked: root.createNote()
            }
        }

        StyledText {
            visible: root.notesError.length > 0
            Layout.fillWidth: true
            text: root.notesError
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        CollectionStateContainer {
            Layout.fillWidth: true
            state: root.notes.length ? CollectionStateContainer.Ready : CollectionStateContainer.Empty
            emptyTitle: "No hotkey notes"
            emptyText: "Add a shortcut note so you can find it later."

            ColumnLayout {
                width: parent.width
                spacing: Tokens.spacing.extraSmall / 2

                Repeater {
                    model: root.notes

                    delegate: NavRow {
                        required property var modelData
                        required property int index
                        first: index === 0
                        last: index === root.notes.length - 1
                        icon: "keyboard"
                        text: modelData.shortcut
                        subtext: modelData.note
                        Accessible.role: Accessible.Button
                        Accessible.name: modelData.shortcut
                        Accessible.description: "Edit saved hotkey note: " + modelData.note
                        onClicked: root.openNote(index)
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        if (notesFile.loaded && notesFile.text().length)
            root.loadNotes(notesFile.text());
        else if (legacyPreferences.notesJson.length)
            root.loadNotes(legacyPreferences.notesJson);
    }
}
