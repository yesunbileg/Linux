pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.services

PageBase {
    id: root

    required property var backend
    property var note: ({ shortcut: "", note: "" })
    property string draftShortcut: ""
    property string draftNote: ""
    property bool loaded: false
    property bool saveErrorVisible: false

    readonly property bool existing: OtherHotkeyStore.selectedIndex >= 0
    title: root.existing ? "Hotkey note" : "New hotkey note"
    isSubPage: true

    function validNotes(value: var): var {
        const entries = Array.isArray(value) ? value : (Array.isArray(value?.notes) ? value.notes : []);
        return entries.filter(item => item && String(item.shortcut ?? "").trim().length && String(item.note ?? "").trim().length)
            .map(item => ({ shortcut: String(item.shortcut).trim(), note: String(item.note).trim() }));
    }

    function load(raw: string): void {
        const notes = root.validNotes(raw ? JSON.parse(raw) : []);
        const selected = OtherHotkeyStore.selectedIndex;
        const found = selected >= 0 && selected < notes.length ? notes[selected] : ({ shortcut: "", note: "" });
        root.note = found;
        root.draftShortcut = found.shortcut;
        root.draftNote = found.note;
        root.loaded = true;
        root.saveErrorVisible = false;
    }

    function loadSafely(raw: string): void {
        try {
            root.load(raw);
        } catch (error) {
            root.load("[]");
            root.saveErrorVisible = true;
        }
    }

    function persist(next: var): void {
        notesFile.setText(JSON.stringify({ version: 1, notes: next }, null, 2) + "\n");
    }

    function saveNote(): void {
        const shortcut = root.draftShortcut.trim();
        const note = root.draftNote.trim();
        if (!shortcut.length || !note.length || !root.loaded)
            return;

        let notes = [];
        try {
            notes = root.validNotes(notesFile.loaded ? notesFile.text() : "[]");
        } catch (error) {
            notes = [];
        }
        const value = { shortcut, note };
        const selected = OtherHotkeyStore.selectedIndex;
        if (selected >= 0 && selected < notes.length)
            notes[selected] = value;
        else {
            notes.push(value);
            OtherHotkeyStore.selectedIndex = notes.length - 1;
        }
        root.note = value;
        root.persist(notes);
        root.nState.closeSubPage();
    }

    function deleteNote(): void {
        if (!root.existing || !root.loaded)
            return;
        let notes = [];
        try {
            notes = root.validNotes(notesFile.loaded ? notesFile.text() : "[]");
        } catch (error) {
            notes = [];
        }
        const selected = OtherHotkeyStore.selectedIndex;
        if (selected >= 0 && selected < notes.length)
            notes.splice(selected, 1);
        root.persist(notes);
        OtherHotkeyStore.selectedIndex = -1;
        root.nState.closeSubPage();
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
                id: notesFile
                path: OtherHotkeyStore.dataPath
                preload: true
                atomicWrites: true
                blockWrites: true
                printErrors: false
                onLoaded: root.loadSafely(text())
                onLoadFailed: root.loadSafely("[]")
                onSaveFailed: root.saveErrorVisible = true
            }
        }

        SectionHeader { first: true; text: "Shortcut" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: shortcutCard.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: shortcutCard
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Shortcut"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftShortcut
                    placeholderText: "e.g. Super + W"
                    leadingIcon: "keyboard"
                    Accessible.name: "Hotkey shortcut"
                    onTextEdited: root.draftShortcut = text
                }
            }
        }

        SectionHeader { text: "Note" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: noteCard.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: noteCard
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Description"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                TextArea {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(120, contentHeight + Tokens.padding.medium)
                    text: root.draftNote
                    placeholderText: "What this shortcut does"
                    wrapMode: TextEdit.Wrap
                    Accessible.name: "Hotkey note"
                    onTextEdited: root.draftNote = text
                }
            }
        }

        StyledText {
            visible: root.saveErrorVisible
            Layout.fillWidth: true
            text: "Hotkey note could not be read or saved."
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium

            TextButton {
                visible: root.existing
                text: "Delete"
                type: TextButton.Text
                onClicked: root.deleteNote()
            }

            Item { Layout.fillWidth: true }

            TextButton {
                text: "Cancel"
                type: TextButton.Text
                onClicked: root.nState.closeSubPage()
            }

            TextButton {
                text: root.existing ? "Save changes" : "Add note"
                type: TextButton.Filled
                enabled: root.draftShortcut.trim().length > 0 && root.draftNote.trim().length > 0
                onClicked: root.saveNote()
            }
        }
    }

    Component.onCompleted: {
        if (notesFile.loaded && notesFile.text().length)
            root.loadSafely(notesFile.text());
        else if (!root.loaded)
            root.loadSafely("[]");
    }
}
