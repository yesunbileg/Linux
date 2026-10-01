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
    title: "Action macro"
    isSubPage: true

    readonly property string slot: backend.formValue("macros", "slot", "5")
    readonly property bool saved: backend.formValue("macros", "saved", "false") === "true"
    readonly property bool nameValid: macroName.text.trim().length > 0 && macroName.text.trim().length <= 80
    readonly property bool nameDirty: macroName.text.trim() !== initialName
    property string initialName: ""
    property string initialNumpad: ""
    property string selectedNumpad: ""
    readonly property bool shortcutDirty: selectedNumpad !== initialNumpad
    property bool overwritePromptVisible: false
    property bool actionPending: false

    function startRecording(): void {
        if (!root.nameValid || root.backend.busy)
            return;
        root.overwritePromptVisible = false;
        root.backend.setFormValue("macros", "name", macroName.text.trim());
        root.backend.runTask("macros", "record", { slot: root.slot, name: macroName.text.trim() });
    }

    function requestRecording(): void {
        if (root.saved)
            root.overwritePromptVisible = true;
        else
            root.startRecording();
    }

    function requestBack(): void {
        if (!root.backend.busy)
            root.nState.closeSubPage();
    }

    Keys.onEscapePressed: event => { root.requestBack(); event.accepted = true; }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Macro slot" }

        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: slotLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            RowLayout {
                id: slotLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                MaterialIcon { text: root.saved ? "automation" : "radio_button_unchecked"; color: Colours.palette.m3primary }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText { text: "Macro " + root.slot; font: Tokens.font.body.medium }
                    StyledText {
                        text: root.saved
                            ? root.backend.formValue("macros", "event_count", "0") + " events · "
                                + (Number(root.backend.formValue("macros", "duration_us", "0")) / 1000000).toFixed(2) + "s"
                            : "No recording saved"
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                    }
                }
            }
        }

        SectionHeader { text: "Numpad shortcut" }
        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: shortcutLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            RowLayout {
                id: shortcutLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText { text: "Alt + right-side number"; font: Tokens.font.body.small }
                    StyledText {
                        text: "Works only while Num Lock is on"
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                    }
                }
                ComboBox {
                    id: numpadChoice
                    model: ["None", "Alt+Num0", "Alt+Num1", "Alt+Num2", "Alt+Num3", "Alt+Num4", "Alt+Num5", "Alt+Num6", "Alt+Num7", "Alt+Num8", "Alt+Num9"]
                    enabled: !root.backend.busy
                    Accessible.name: "Macro numpad shortcut"
                    onActivated: index => root.selectedNumpad = index === 0 ? "" : String(index - 1)
                }
            }
        }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: nameLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: nameLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small
                StyledText { text: "Name"; font: Tokens.font.body.small }
                StyledTextField {
                    id: macroName
                    Layout.fillWidth: true
                    text: root.backend.formValue("macros", "name", "Macro " + root.slot)
                    placeholderText: "Open Codex"
                    maximumLength: 80
                    enabled: !root.backend.busy
                    Accessible.name: "Action macro name"
                    onTextEdited: root.backend.setFormValue("macros", "name", text)
                }
            }
        }

        StyledText {
            visible: !root.nameValid && macroName.text.length > 0
            Layout.fillWidth: true
            text: "Enter a name up to 80 characters."
            color: Colours.palette.m3error
            font: Tokens.font.label.small
        }

        SectionHeader { text: "Recording" }
        ActionRow {
            first: true
            last: true
            label: root.saved ? "Record again" : "Record macro"
            description: "Start arms this slot · Alt+F9 starts and saves recording"
            icon: "fiber_manual_record"
            buttonText: "Start"
            actionEnabled: root.nameValid && !root.backend.busy
            onTriggered: root.requestRecording()
        }

        ConnectedRect {
            visible: root.overwritePromptVisible
            Layout.fillWidth: true
            implicitHeight: overwriteLayout.implicitHeight + Tokens.padding.medium * 2
            RowLayout {
                id: overwriteLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.small
                StyledText {
                    Layout.fillWidth: true
                    text: "Replace the current Macro " + root.slot + " recording? It stays safe until the new recording saves."
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.WordWrap
                }
                TextButton { text: "Cancel"; type: TextButton.Text; onClicked: root.overwritePromptVisible = false }
                TextButton { text: "Replace"; type: TextButton.Tonal; onClicked: root.startRecording() }
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: root.backend.busy && root.backend.operationModule === "macros"
                ? (root.backend.taskStage === "record" ? "Armed/recording · use Alt+F9" : root.backend.taskStage)
                : "Mouse/touchpad cursor paths, click points, key timing, and semantic gestures are saved. Scroll is ignored."
            color: root.backend.busy && root.backend.operationModule === "macros" ? Colours.palette.m3primary : Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            TextButton {
                visible: root.saved
                text: "Delete"
                type: TextButton.Text
                enabled: !root.backend.busy
                onClicked: root.backend.requestConfirmation(
                    "macros", "delete", { slot: root.slot }, false,
                    "Delete action macro?",
                    "This removes Macro " + root.slot + " · " + macroName.text.trim() + " and its numpad shortcut.",
                    "Only this local macro slot is removed.",
                    "Deletion is not automatically reversible; record the slot again to recreate it.")
            }
            TextButton {
                visible: root.saved
                text: "Play"
                type: TextButton.Tonal
                enabled: !root.backend.busy
                onClicked: root.backend.runAction("macros", "play", { slot: root.slot })
            }
            Item { Layout.fillWidth: true }
            TextButton { text: "Back"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: root.requestBack() }
            TextButton {
                text: "Save"
                type: TextButton.Filled
                enabled: root.nameValid && (root.nameDirty || root.shortcutDirty) && !root.backend.busy
                onClicked: {
                    root.actionPending = true;
                    root.backend.runAction("macros", "configure", {
                        slot: root.slot,
                        name: macroName.text.trim(),
                        numpad: root.selectedNumpad.length ? root.selectedNumpad : "none"
                    });
                }
            }
        }

        Connections {
            target: root.backend
            function onOperationFinished(): void {
                const result = root.backend.lastResult ?? {};
                if (result.module !== "macros")
                    return;
                root.backend.refreshStatus("macros");
                if (result.ok === true && result.action === "configure") {
                    root.initialName = macroName.text.trim();
                    root.initialNumpad = root.selectedNumpad;
                    root.actionPending = false;
                    root.nState.closeSubPage();
                } else if (result.ok === true && result.action === "delete") {
                    root.backend.setFormValue("macros", "saved", "false");
                    root.nState.closeSubPage();
                } else if (result.ok === true && result.action === "record") {
                    root.backend.setFormValue("macros", "saved", "true");
                    root.initialName = macroName.text.trim();
                }
            }
        }
    }

    Component.onCompleted: {
        initialName = backend.formValue("macros", "name", "Macro " + slot);
        initialNumpad = backend.formValue("macros", "numpad", "");
        selectedNumpad = initialNumpad;
        numpadChoice.currentIndex = selectedNumpad.length ? Number(selectedNumpad) + 1 : 0;
        macroName.forceActiveFocus();
    }
}
