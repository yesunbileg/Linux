pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.yesko as Yesko
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Saved Area OCR"
    isSubPage: true

    property bool savePending: false
    property bool selectPending: false
    property bool discardPromptVisible: false
    property string initialX: ""
    property string initialY: ""
    property string initialWidth: ""
    property string initialHeight: ""

    readonly property bool xValid: /^-?\d+$/.test(xField.text)
        && Number(xField.text) >= -32768 && Number(xField.text) <= 32768
    readonly property bool yValid: /^-?\d+$/.test(yField.text)
        && Number(yField.text) >= -32768 && Number(yField.text) <= 32768
    readonly property bool widthValid: /^\d+$/.test(widthField.text)
        && Number(widthField.text) >= 1 && Number(widthField.text) <= 32768
    readonly property bool heightValid: /^\d+$/.test(heightField.text)
        && Number(heightField.text) >= 1 && Number(heightField.text) <= 32768
    readonly property bool valuesValid: xValid && yValid && widthValid && heightValid
    readonly property bool dirty: xField.text !== initialX || yField.text !== initialY
        || widthField.text !== initialWidth || heightField.text !== initialHeight

    function requestBack(): void {
        if (root.dirty && !root.savePending)
            root.discardPromptVisible = true;
        else
            root.nState.closeSubPage();
    }

    function saveArea(): void {
        if (!root.valuesValid || root.savePending)
            return;
        root.savePending = true;
        root.backend.runAction("tools", "screen_to_text_area_save", {
            x: xField.text,
            y: yField.text,
            width: widthField.text,
            height: heightField.text
        });
    }

    function selectArea(): void {
        if (root.backend.busy || root.savePending || root.selectPending)
            return;
        root.selectPending = true;
        root.backend.runAction("tools", "screen_to_text_area_select", {});
        if (root.backend.busy)
            Yesko.WindowFactory.hideForTask();
    }

    Keys.onEscapePressed: event => { root.requestBack(); event.accepted = true; }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Capture area" }

        ActionRow {
            first: true
            label: "Select on screen"
            description: "Draw the area with the mouse; its coordinates save automatically"
            icon: "crop_free"
            buttonText: "Select"
            actionEnabled: !root.backend.busy && !root.savePending && !root.selectPending
            onTriggered: root.selectArea()
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: positionLayout.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: positionLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Position"; font: Tokens.font.body.small }
                StyledText { text: "Top-left pixel of the saved screen region"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField {
                        id: xField
                        Layout.fillWidth: true
                        text: root.backend.formValue("screen_to_text_area", "x", "0")
                        placeholderText: "X"
                        validator: IntValidator { bottom: -32768; top: 32768 }
                        inputMethodHints: Qt.ImhFormattedNumbersOnly
                        enabled: !root.backend.busy && !root.savePending
                        Accessible.name: "Saved area X coordinate"
                        onTextEdited: root.backend.setFormValue("screen_to_text_area", "x", text)
                    }
                    StyledTextField {
                        id: yField
                        Layout.fillWidth: true
                        text: root.backend.formValue("screen_to_text_area", "y", "0")
                        placeholderText: "Y"
                        validator: IntValidator { bottom: -32768; top: 32768 }
                        inputMethodHints: Qt.ImhFormattedNumbersOnly
                        enabled: !root.backend.busy && !root.savePending
                        Accessible.name: "Saved area Y coordinate"
                        onTextEdited: root.backend.setFormValue("screen_to_text_area", "y", text)
                    }
                }
            }
        }

        ConnectedRect {
            last: true
            Layout.fillWidth: true
            implicitHeight: sizeLayout.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: sizeLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Size"; font: Tokens.font.body.small }
                StyledText { text: "Width and height in physical screen pixels"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField {
                        id: widthField
                        Layout.fillWidth: true
                        text: root.backend.formValue("screen_to_text_area", "width")
                        placeholderText: "Width"
                        validator: IntValidator { bottom: 1; top: 32768 }
                        inputMethodHints: Qt.ImhDigitsOnly
                        enabled: !root.backend.busy && !root.savePending
                        Accessible.name: "Saved area width"
                        onTextEdited: root.backend.setFormValue("screen_to_text_area", "width", text)
                    }
                    StyledTextField {
                        id: heightField
                        Layout.fillWidth: true
                        text: root.backend.formValue("screen_to_text_area", "height")
                        placeholderText: "Height"
                        validator: IntValidator { bottom: 1; top: 32768 }
                        inputMethodHints: Qt.ImhDigitsOnly
                        enabled: !root.backend.busy && !root.savePending
                        Accessible.name: "Saved area height"
                        onTextEdited: root.backend.setFormValue("screen_to_text_area", "height", text)
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            text: "Super+R captures this exact area and copies recognized text. Super+Shift+T still opens one-off selection."
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        StyledText {
            visible: !root.valuesValid && (xField.text.length || yField.text.length || widthField.text.length || heightField.text.length)
            Layout.fillWidth: true
            text: "Use whole pixels. X/Y: -32768–32768. Width/height: 1–32768."
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            Item { Layout.fillWidth: true }
            TextButton {
                text: "Cancel"
                type: TextButton.Text
                enabled: !root.backend.busy
                onClicked: root.requestBack()
            }
            TextButton {
                text: "Save area"
                type: TextButton.Filled
                enabled: root.valuesValid && root.dirty && !root.backend.busy && !root.savePending
                onClicked: root.saveArea()
            }
        }

        StyledText {
            visible: root.savePending || root.selectPending
            Layout.fillWidth: true
            text: root.selectPending ? "Select an area on screen…" : "Saving area…"
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.small
        }

        ConnectedRect {
            visible: root.discardPromptVisible
            Layout.fillWidth: true
            implicitHeight: discardRow.implicitHeight + Tokens.padding.medium * 2
            RowLayout {
                id: discardRow
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                StyledText { Layout.fillWidth: true; text: "Discard unsaved area changes?"; color: Colours.palette.m3onSurfaceVariant }
                TextButton { text: "Keep editing"; type: TextButton.Text; onClicked: root.discardPromptVisible = false }
                TextButton { text: "Discard"; type: TextButton.Tonal; onClicked: root.nState.closeSubPage() }
            }
        }

        Connections {
            target: root.backend
            function onOperationFinished(): void {
                if (!root.savePending)
                    if (!root.selectPending)
                        return;
                const result = root.backend.lastResult ?? {};
                if (result.module === "tools" && result.action === "screen_to_text_area_save") {
                    root.savePending = false;
                    if (result.ok === true && result.state === "success")
                        root.nState.closeSubPage();
                }
                if (result.module === "tools" && result.action === "screen_to_text_area_select") {
                    root.selectPending = false;
                    if (result.ok === true && result.state === "success")
                        root.nState.closeSubPage();
                }
            }
        }
    }

    Component.onCompleted: {
        initialX = backend.formValue("screen_to_text_area", "x", "0");
        initialY = backend.formValue("screen_to_text_area", "y", "0");
        initialWidth = backend.formValue("screen_to_text_area", "width");
        initialHeight = backend.formValue("screen_to_text_area", "height");
        xField.forceActiveFocus();
    }
}
