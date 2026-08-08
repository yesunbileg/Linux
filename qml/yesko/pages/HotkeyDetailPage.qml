pragma ComponentBehavior: Bound

import QtQuick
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
    readonly property bool hotkeyKeyValid: /^(?:[A-Z]|F(?:[1-9]|1[0-2]))$/.test(hotkeyKey.text.trim().toUpperCase())

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Shortcut" }

        InfoRow {
            first: true
            label: "Binding"
            subtext: "The key used with Alt"
            value: "Alt+" + (hotkeyKey.text.length ? hotkeyKey.text.toUpperCase() : "—")
            icon: "keyboard"
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: keyLayout.implicitHeight + Tokens.padding.medium * 2

            RowLayout {
                id: keyLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                MaterialIcon { text: "key"; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    id: hotkeyKey
                    Layout.fillWidth: true
                    text: root.backend.formValue("hotkeys", "key")
                    placeholderText: "A–Z or F1–F12"
                    Accessible.name: "Saved text hotkey key"
                    enabled: !root.backend.busy
                    onTextEdited: root.backend.setFormValue("hotkeys", "key", text.toUpperCase())
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: hotkeyKey.text.length > 0 && !root.hotkeyKeyValid
            text: "Use A–Z or F1–F12. Alt+0 through Alt+9 are reserved for clipboard history."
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
                StyledTextField {
                    id: actionText
                    Layout.fillWidth: true
                    text: root.backend.formValue("hotkeys", "text")
                    placeholderText: "Shortcut text"
                    enabled: !root.backend.busy && !root.savePending
                    onTextEdited: root.backend.setFormValue("hotkeys", "text", text)
                }
            }
        }

        StableToggleRow {
            last: true
            text: "Text hotkeys"
            subtext: "Applies to every shortcut in the vault"
            checked: root.backend.moduleData("hotkeys").enabled === true
            enabled: !root.backend.busy
            onToggled: nextChecked => root.backend.runAction("hotkeys", nextChecked ? "enable" : "disable", {})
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
                    "This removes Alt+" + hotkeyKey.text.toUpperCase() + " from the vault.",
                    "Only this managed shortcut will be deleted.",
                    "Deletion is not automatically reversible; recreate it with Add.")
            }

            Item { Layout.fillWidth: true }

            TextButton {
                text: "Cancel"
                type: TextButton.Text
                enabled: !root.backend.busy
                onClicked: root.nState.closeSubPage()
            }

            TextButton {
                text: root.existing ? "Save changes" : "Add hotkey"
                type: TextButton.Filled
                enabled: root.hotkeyKeyValid && actionText.text.trim().length > 0 && !root.backend.busy && !root.savePending
                onClicked: {
                    root.savePending = true;
                    root.backend.runAction("hotkeys", "snippet_save", {
                        key: hotkeyKey.text.toUpperCase(),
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

        Connections {
            target: root.backend
            function onOperationFinished(): void {
                if (!root.savePending)
                    return;
                const result = root.backend.lastResult ?? {};
                if (result.module === "hotkeys" && result.action === "snippet_save") {
                    root.savePending = false;
                    if (result.ok === true && result.state === "success") {
                        root.backend.refreshStatus("hotkeys");
                        root.nState.closeSubPage();
                    }
                }
            }
        }
    }
}
