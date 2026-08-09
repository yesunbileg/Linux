pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Hotkeys"

    property var notes: []
    property int editingIndex: -1

    function loadNotes(): void {
        try {
            const parsed = JSON.parse(preferences.notesJson || "[]");
            root.notes = Array.isArray(parsed) ? parsed.filter(note => note && note.shortcut && note.note) : [];
        } catch (error) {
            root.notes = [];
        }
    }

    function persistNotes(next: var): void {
        root.notes = next;
        preferences.notesJson = JSON.stringify(next);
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
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        PersistentProperties {
            id: preferences
            property string notesJson: "[]"
            reloadableId: "yesko-hotkey-notes"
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
                    Keys.onReturnPressed: root.saveNote()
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

        CollectionStateContainer {
            Layout.fillWidth: true
            Layout.fillHeight: true
            state: root.notes.length ? CollectionStateContainer.Ready : CollectionStateContainer.Empty
            emptyTitle: "No hotkey notes"
            emptyText: "Save a shortcut note so you can find it later."

            ListView {
                anchors.fill: parent
                clip: true
                spacing: Tokens.spacing.extraSmall
                model: root.notes
                reuseItems: true
                delegate: ConnectedRect {
                    required property var modelData
                    required property int index
                    width: parent ? parent.width : 0
                    implicitHeight: row.implicitHeight + Tokens.padding.medium * 2
                    RowLayout {
                        id: row
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        MaterialIcon { text: "sticky_note_2"; color: Colours.palette.m3onSurfaceVariant }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { Layout.fillWidth: true; text: modelData.shortcut; font: Tokens.font.body.small; elide: Text.ElideRight }
                            StyledText { Layout.fillWidth: true; text: modelData.note; color: Colours.palette.m3outline; font: Tokens.font.label.small; elide: Text.ElideRight }
                        }
                        TextButton { text: "Edit"; type: TextButton.Text; onClicked: root.editNote(index) }
                        TextButton { text: "Delete"; type: TextButton.Text; onClicked: root.removeNote(index) }
                    }
                }
            }
        }
    }

    Component.onCompleted: root.loadNotes()
}
