pragma ComponentBehavior: Bound

import QtQuick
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
    title: "Input"
    property int restoreFocusIndex: -1
    readonly property var hotkeys: backend.moduleData("hotkeys")
    readonly property var snippets: hotkeys.snippets ?? []
    readonly property var tools: backend.moduleData("tools")
    readonly property bool screenToTextAvailable: tools.tools?.screen_to_text === true
    readonly property var screenToTextArea: tools.screen_to_text_area ?? ({})

    function pageActivated(): void {
        backend.refreshStatus("hotkeys");
        if (restoreFocusIndex >= 0)
            Qt.callLater(() => hotkeyRepeater.itemAt(restoreFocusIndex)?.forceActiveFocus());
    }

    function openHotkey(item: var, index: int): void {
        restoreFocusIndex = index;
        backend.setFormValue("hotkeys", "id", item.id ?? "");
        backend.setFormValue("hotkeys", "key", item.key ?? "");
        backend.setFormValue("hotkeys", "text", item.text ?? "");
        nState.openSubPage(1);
    }

    function createHotkey(): void {
        restoreFocusIndex = -1;
        backend.setFormValue("hotkeys", "id", "");
        backend.setFormValue("hotkeys", "key", "");
        backend.setFormValue("hotkeys", "text", "");
        nState.openSubPage(1);
    }

    function openScreenToTextArea(): void {
        const area = root.screenToTextArea;
        const configured = area.configured === true;
        backend.setFormValue("screen_to_text_area", "configured", configured ? "true" : "false");
        backend.setFormValue("screen_to_text_area", "x", String(area.x ?? 0));
        backend.setFormValue("screen_to_text_area", "y", String(area.y ?? 0));
        backend.setFormValue("screen_to_text_area", "width", configured ? String(area.width ?? "") : "");
        backend.setFormValue("screen_to_text_area", "height", configured ? String(area.height ?? "") : "");
        nState.openSubPage(2);
    }

    function configureScreenToTextArea(): void {
        if (root.screenToTextArea.configured === true)
            root.openScreenToTextArea();
        else {
            root.backend.runAction("tools", "screen_to_text_area_select", {});
            if (root.backend.busy)
                Yesko.WindowFactory.hideForTask();
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Text hotkeys" }
        StableToggleRow {
            first: true
            last: true
            text: "Text hotkeys"
            subtext: root.hotkeys.enabled === true ? "Enabled · " + root.snippets.length + " saved" : "Disabled"
            checked: root.hotkeys.enabled === true
            enabled: !root.backend.busy
            onToggled: value => root.backend.runAction("hotkeys", value ? "enable" : "disable", {})
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            StyledText { Layout.fillWidth: true; text: "Saved hotkeys"; font: Tokens.font.title.small }
            TextButton {
                text: "Add hotkey"
                type: TextButton.Filled
                enabled: !root.backend.busy
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Add hotkey"
                Accessible.description: "Create a saved text shortcut"
                onClicked: root.createHotkey()
            }
        }

        CollectionStateContainer {
            Layout.fillWidth: true
            state: root.backend.statusModule !== "hotkeys" && Object.keys(root.hotkeys).length === 0
                ? CollectionStateContainer.Loading
                : root.snippets.length === 0 ? CollectionStateContainer.Empty : CollectionStateContainer.Ready
            emptyTitle: "No saved hotkeys"
            emptyText: "Add a shortcut to insert frequently used text."

            ColumnLayout {
                width: parent.width
                spacing: Tokens.spacing.extraSmall / 2
                Repeater {
                    id: hotkeyRepeater
                    model: root.snippets
                    delegate: ConnectedRect {
                        id: hotkeyRow
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: rowLayout.implicitHeight + Tokens.padding.medium * 2
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: "Alt+" + modelData.key
                        Accessible.description: "Edit saved text: " + String(modelData.text ?? "").replace(/\n/g, " ")
                        Keys.onReturnPressed: root.openHotkey(modelData, index)
                        Keys.onSpacePressed: root.openHotkey(modelData, index)
                        Rectangle { anchors.fill: parent; color: "transparent"; border.width: hotkeyRow.activeFocus ? 2 : 0; border.color: Colours.palette.m3primary; radius: Tokens.rounding.medium }
                        StateLayer { anchors.fill: parent; onClicked: root.openHotkey(hotkeyRow.modelData, hotkeyRow.index) }
                        RowLayout {
                            id: rowLayout
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.medium
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            MaterialIcon { text: "keyboard"; color: Colours.palette.m3onSurfaceVariant }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                StyledText { Layout.fillWidth: true; text: "Alt+" + hotkeyRow.modelData.key; font: Tokens.font.body.small }
                                StyledText { Layout.fillWidth: true; text: String(hotkeyRow.modelData.text ?? "").replace(/\n/g, " "); color: Colours.palette.m3outline; font: Tokens.font.label.small; elide: Text.ElideRight }
                            }
                            MaterialIcon { text: "chevron_right"; color: Colours.palette.m3onSurfaceVariant }
                        }
                    }
                }
            }
        }

        SectionHeader { text: "Input tools" }
        ActionRow {
            visible: root.screenToTextAvailable
            first: true
            label: "Screen to Text"
            description: "Super+Shift+T · Select an area once"
            icon: "text_snippet"
            buttonText: "Select area"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runAction("tools", "screen_to_text", {})
        }
        ActionRow {
            visible: root.screenToTextAvailable
            label: "Saved Area OCR"
            description: root.screenToTextArea.configured === true
                ? "Super+R · " + root.screenToTextArea.x + "," + root.screenToTextArea.y
                    + " · " + root.screenToTextArea.width + "×" + root.screenToTextArea.height
                : "Super+R · No area saved"
            icon: "crop_free"
            buttonText: root.screenToTextArea.configured === true ? "Edit" : "Set area"
            actionEnabled: !root.backend.busy
            onTriggered: root.configureScreenToTextArea()
        }
        ActionRow { first: !root.screenToTextAvailable; label: "Rebuild hotkeys"; description: "Refresh keyboard shortcuts"; icon: "refresh"; buttonText: "Rebuild"; actionEnabled: !root.backend.busy; onTriggered: root.backend.runAction("hotkeys", "regenerate", {}) }
        ActionRow { last: true; label: "Safe hotkey test"; description: "Check without inserting text"; icon: "troubleshoot"; buttonText: "Test"; actionEnabled: !root.backend.busy; onTriggered: root.backend.runAction("hotkeys", "probe", {}) }

        OutputCard { backend: root.backend; moduleName: "hotkeys" }
        OutputCard { backend: root.backend; moduleName: "tools"; successText: "Screen to Text capture started" }
    }

    Component.onCompleted: pageActivated()
}
