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
import qs.modules.yesko.components

Item {
    id: root

    required property var backend
    implicitWidth: 480
    implicitHeight: notesLayout.implicitHeight

    property var notes: []
    property int editingIndex: -1
    property string notesError: ""
    readonly property string projectRoot: Quickshell.env("YESKO_PROJECT_ROOT")
        || (Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/04-CONTROL-BACKEND")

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

    function persistNotes(next: var): void {
        root.notes = next;
        // Keep the legacy reload-only value as a migration/fallback, but make
        // the JSON file the durable source of truth across shell restarts.
        legacyPreferences.notesJson = JSON.stringify(next);
        root.notesError = "";
        notesFile.setText(JSON.stringify({ version: 1, notes: next }, null, 2) + "\n");
    }

    function clearEditor(): void {
        root.editingIndex = -1;
        shortcut.text = "";
        note.text = "";
        shortcut.forceActiveFocus();
    }

    function saveNote(): void {
        const shortcutText = shortcut.text.trim();
        const noteText = note.text.trim();
        if (!shortcutText.length || !noteText.length)
            return;
        const next = root.notes.slice();
        const value = { shortcut: shortcutText, note: noteText };
        if (root.editingIndex >= 0 && root.editingIndex < next.length)
            next[root.editingIndex] = value;
        else
            next.push(value);
        root.persistNotes(next);
        root.clearEditor();
    }

    function editNote(index: int): void {
        const value = root.notes[index];
        if (!value)
            return;
        root.editingIndex = index;
        shortcut.text = value.shortcut;
        note.text = value.note;
        shortcut.forceActiveFocus();
    }

    function removeNote(index: int): void {
        const next = root.notes.slice();
        next.splice(index, 1);
        root.persistNotes(next);
        if (root.editingIndex === index)
            root.clearEditor();
        else if (root.editingIndex > index)
            root.editingIndex -= 1;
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
            path: root.projectRoot + "/data/hotkey-notes.json"
            preload: true
            atomicWrites: true
            blockWrites: true
            printErrors: false
            onLoaded: root.loadNotes(text())
            onLoadFailed: {
                // Migrate notes that were created before durable storage was
                // introduced. A missing file is a normal first-run state.
                root.loadNotes(legacyPreferences.notesJson || "[]");
            }
            onSaveFailed: root.notesError = "Hotkey notes could not be saved.";
        }

        SectionHeader { first: true; text: "Hotkeys list" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: editor.implicitHeight + Tokens.padding.large

            ColumnLayout {
                id: editor
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.small

                StyledTextField {
                    id: shortcut
                    Layout.fillWidth: true
                    placeholderText: "Shortcut, e.g. Super + W"
                    leadingIcon: "keyboard"
                    Accessible.name: "Shortcut note key"
                    Keys.onReturnPressed: note.forceActiveFocus()
                }
                StyledTextField {
                    id: note
                    Layout.fillWidth: true
                    placeholderText: "Note, e.g. Chrome"
                    leadingIcon: "sticky_note_2"
                    Accessible.name: "Shortcut note text"
                    Keys.onReturnPressed: root.saveNote()
                }
                RowLayout {
                    Layout.fillWidth: true
                    TextButton {
                        Layout.fillWidth: true
                        text: root.editingIndex >= 0 ? "Save note" : "Add note"
                        type: TextButton.Filled
                        enabled: shortcut.text.trim().length > 0 && note.text.trim().length > 0
                        onClicked: root.saveNote()
                    }
                    TextButton {
                        visible: root.editingIndex >= 0
                        text: "Cancel"
                        type: TextButton.Text
                        onClicked: root.clearEditor()
                    }
                }
            }
        }

        SectionHeader { text: "Saved notes" }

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
            emptyText: "Save a shortcut note so you can find it later."

            ColumnLayout {
                width: parent.width
                spacing: Tokens.spacing.extraSmall / 2

                Repeater {
                    model: root.notes

                    delegate: ConnectedRect {
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: row.implicitHeight + Tokens.padding.medium * 2
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.shortcut
                    Accessible.description: "Edit shortcut note: " + modelData.note
                    Keys.onReturnPressed: root.editNote(index)
                    Keys.onSpacePressed: root.editNote(index)

                    StateLayer {
                        anchors.fill: parent
                        onClicked: root.editNote(index)
                    }

                    RowLayout {
                        id: row
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        anchors.leftMargin: Tokens.padding.large
                        anchors.rightMargin: Tokens.padding.large
                        MaterialIcon { text: "sticky_note_2"; color: Colours.palette.m3onSurfaceVariant }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { Layout.fillWidth: true; text: modelData.shortcut; elide: Text.ElideRight }
                            StyledText { Layout.fillWidth: true; text: modelData.note; color: Colours.palette.m3outline; elide: Text.ElideRight }
                        }
                        TextButton { text: "Edit"; type: TextButton.Text; onClicked: root.editNote(index) }
                        TextButton { text: "Delete"; type: TextButton.Text; onClicked: root.removeNote(index) }
                    }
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
