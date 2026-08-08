import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "System Health"

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Diagnostics" }
        ActionRow { first: true; actionEnabled: !root.backend.busy; label: "Full diagnostics"; description: "Run every non-interactive YESKO component check"; icon: "health_and_safety"; onTriggered: root.backend.runTask("health", "full", {}) }
        ActionRow { actionEnabled: !root.backend.busy; label: "Touchpad component"; description: "Validate gesture configuration and dependencies"; icon: "touch_app"; onTriggered: root.backend.runTask("health", "touchpad", {}) }
        ActionRow { last: true; actionEnabled: !root.backend.busy; label: "Hotkey component"; description: "Probe the live hotkey path without pasting"; icon: "keyboard"; onTriggered: root.backend.runTask("health", "hotkeys", {}) }

        OutputCard { backend: root.backend }
    }

    function pageActivated(): void { backend.refreshStatus("health"); }
    Component.onCompleted: pageActivated()
}
