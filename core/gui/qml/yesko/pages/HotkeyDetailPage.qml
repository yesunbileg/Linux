pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: backend.formValue("hotkeys", "id").length ? "Hotkey details" : "New hotkey"
    isSubPage: true

    readonly property bool existing: backend.formValue("hotkeys", "id").length > 0
    property bool savePending: false
    property string saveError: ""
    property string initialKey: ""
    property string initialText: ""
    property string shortcutMode: "Alt"
    readonly property string shortcutKey: (shortcutMode === "Alt" ? "ALT+" : "ALT+CAPS+") + hotkeyKey.text.trim().toUpperCase()
    readonly property string shortcutLabel: shortcutMode + "+" + hotkeyKey.text.trim().toUpperCase()
    property bool discardPromptVisible: false
    readonly property bool hotkeyKeyValid: /^[A-Z]$/.test(hotkeyKey.text.trim().toUpperCase())
    readonly property bool dirty: shortcutKey !== initialKey || actionText.text !== initialText

    function requestBack(): void {
        if (root.dirty && !root.savePending)
            root.discardPromptVisible = true;
        else
            root.nState.closeSubPage();
    }

    Keys.onEscapePressed: event => { root.requestBack(); event.accepted = true; }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Shortcut" }

        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: ["Alt", "Alt+Caps"]
                delegate: TextButton {
                    required property string modelData
                    text: modelData
                    type: root.shortcutMode === modelData ? TextButton.Filled : TextButton.Tonal
                    enabled: !root.backend.busy && !root.savePending
                    onClicked: {
                        root.shortcutMode = modelData;
                        root.backend.setFormValue("hotkeys", "key", root.shortcutKey);
                    }
                }
            }
        }

        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: keyLayout.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: keyLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                StyledText { text: root.shortcutMode + " +"; font: Tokens.font.body.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    id: hotkeyKey
                    Layout.fillWidth: true
                    placeholderText: "A–Z"
                    Accessible.name: "Saved text hotkey key"
                    enabled: !root.backend.busy
                    onTextEdited: root.backend.setFormValue("hotkeys", "key", root.shortcutKey)
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: hotkeyKey.text.length > 0 && !root.hotkeyKeyValid
            text: "Use A–Z."
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: actionLayout.implicitHeight + Tokens.padding.medium * 2

            ColumnLayout {
                id: actionLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Action text"; font: Tokens.font.body.small }
                StyledText { text: "Text inserted when the shortcut is pressed"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
                ScrollView {
                    Layout.fillWidth: true
                    implicitHeight: 120
                    TextArea {
                    id: actionText
                    text: root.backend.formValue("hotkeys", "text")
                    placeholderText: "Text inserted by this shortcut"
                    wrapMode: TextEdit.Wrap
                    enabled: !root.backend.busy && !root.savePending
                    onTextEdited: root.backend.setFormValue("hotkeys", "text", text)
                    Accessible.name: "Text to insert"
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large

            TextButton {
                visible: root.existing
                text: "Delete"
                type: TextButton.Text
                enabled: !root.backend.busy && !root.savePending
                onClicked: root.backend.requestConfirmation(
                    "hotkeys", "snippet_delete", { id: root.backend.formValue("hotkeys", "id") }, false,
                    "Delete saved hotkey?",
                    "This removes " + root.shortcutLabel + " from saved text hotkeys.",
                    "Only this managed shortcut will be deleted.",
                    "Deletion is not automatically reversible; recreate it with Add.")
            }

            Item { Layout.fillWidth: true }

            TextButton {
                text: "Cancel"
                type: TextButton.Text
                enabled: !root.backend.busy
                onClicked: root.requestBack()
            }

            TextButton {
                text: root.existing ? "Save changes" : "Add hotkey"
                type: TextButton.Filled
                enabled: root.hotkeyKeyValid && actionText.text.trim().length > 0 && !root.backend.busy && !root.savePending
                onClicked: {
                    root.saveError = "";
                    root.savePending = true;
                    root.backend.runAction("hotkeys", "snippet_save", {
                        key: root.shortcutKey,
                        text: actionText.text,
                        id: root.backend.formValue("hotkeys", "id")
                    });
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.savePending
            text: "Saving shortcut…"
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.small
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.saveError.length > 0
            text: root.saveError
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
            Accessible.name: text
        }

        ConnectedRect {
            visible: root.discardPromptVisible
            Layout.fillWidth: true
            implicitHeight: discardRow.implicitHeight + Tokens.padding.medium * 2
            RowLayout {
                id: discardRow
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                StyledText { Layout.fillWidth: true; text: "Discard unsaved changes?"; color: Colours.palette.m3onSurfaceVariant }
                TextButton { text: "Keep editing"; type: TextButton.Text; onClicked: root.discardPromptVisible = false }
                TextButton { text: "Discard"; type: TextButton.Tonal; onClicked: root.nState.closeSubPage() }
            }
        }

        Connections {
            target: root.backend
            function onOperationFinished(): void {
                const result = root.backend.lastResult ?? {};
                if (result.module !== "hotkeys")
                    return;
                if ((result.action === "snippet_save" || result.action === "snippet_delete") && result.ok !== true)
                    root.saveError = result.technicalDetails || result.error || result.humanSummary || "The action failed.";
                if (result.action === "snippet_save" && root.savePending) {
                    root.savePending = false;
                    if (result.ok === true && result.state === "success")
                        root.nState.closeSubPage();
                    return;
                }
                if (result.action === "snippet_delete"
                        && result.ok === true && result.state === "success")
                    root.nState.closeSubPage();
            }
        }
    }

    Component.onCompleted: {
        initialKey = backend.formValue("hotkeys", "key");
        initialText = backend.formValue("hotkeys", "text");
        shortcutMode = initialKey.startsWith("ALT+CAPS+") ? "Alt+Caps" : "Alt";
        hotkeyKey.text = initialKey.split("+").pop();
        hotkeyKey.forceActiveFocus();
    }
}
