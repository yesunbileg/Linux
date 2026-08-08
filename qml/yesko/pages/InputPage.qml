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
    title: "Input"

    function pageActivated(): void { backend.refreshStatus("hotkeys"); }

    readonly property var hotkeys: backend.moduleData("hotkeys")
    readonly property var touchpad: backend.moduleData("touchpad")
    readonly property var snippets: hotkeys.snippets ?? []

    function openHotkey(item: var): void {
        backend.setFormValue("hotkeys", "id", item.id ?? "");
        backend.setFormValue("hotkeys", "key", item.key ?? "");
        backend.setFormValue("hotkeys", "text", item.text ?? "");
        nState.openSubPage(1);
    }

    function createHotkey(): void {
        backend.setFormValue("hotkeys", "id", "");
        backend.setFormValue("hotkeys", "key", "");
        backend.setFormValue("hotkeys", "text", "");
        nState.openSubPage(1);
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Hotkey Vault" }

        StableToggleRow {
            first: true
            last: root.snippets.length === 0
            text: "Text hotkeys"
            subtext: root.hotkeys.enabled === true ? root.snippets.length + " saved shortcuts" : "Disabled"
            checked: root.hotkeys.enabled === true
            enabled: !root.backend.busy
            onToggled: nextChecked => root.backend.runAction("hotkeys", nextChecked ? "enable" : "disable", {})
        }

        Repeater {
            model: root.snippets

            delegate: NavRow {
                required property var modelData
                required property int index
                icon: "keyboard"
                label: "Alt+" + modelData.key
                status: String(modelData.text ?? "").replace(/\n/g, " ")
                last: index === root.snippets.length - 1
                onClicked: root.openHotkey(modelData)
            }
        }

        SectionHeader { text: "Diagnostics" }
        ActionRow {
            first: true
            label: "Rebuild hotkeys"
            description: "Refresh your keyboard shortcuts"
            icon: "refresh"
            buttonText: "Rebuild"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runAction("hotkeys", "regenerate", {})
        }
        ActionRow {
            label: "Test hotkeys safely"
            description: "Check the hotkey path without inserting text"
            icon: "troubleshoot"
            buttonText: "Test"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runAction("hotkeys", "probe", {})
        }
        ActionRow {
            last: true
            label: "Calibrate touchpad"
            description: "Open the guided gesture calibration"
            icon: "tune"
            buttonText: "Calibrate"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runAction("touchpad", "calibrate", {})
        }

        OutputCard { backend: root.backend; moduleName: "hotkeys" }
    }

    Component.onCompleted: pageActivated()
}
