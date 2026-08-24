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
    title: "Syncthing"

    readonly property var data: backend.moduleData("tools")
    readonly property var toolState: data.tools ?? ({})
    readonly property bool available: toolState.syncthing === true

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Service" }
        InfoRow {
            first: true
            label: "Syncthing"
            subtext: root.available ? "Local sync service is installed" : "Command was not found"
            icon: "sync"
            iconColour: root.available ? Colours.palette.m3primary : Colours.palette.m3error
            value: root.available ? "Available" : "Unavailable"
        }

        ActionRow {
            label: "Web interface"
            description: "Open Syncthing in the local browser"
            icon: "open_in_browser"
            buttonText: "Open"
            actionEnabled: root.available && !root.backend.busy
            onTriggered: root.backend.runAction("tools", "syncthing", {})
        }

        ActionRow {
            last: true
            label: "Syncthing status"
            description: "Read the current service availability"
            icon: "refresh"
            buttonText: "Refresh"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.refreshStatus("tools")
        }

        OutputCard {
            backend: root.backend
            moduleName: "tools"
        }
    }

    function pageActivated(): void { backend.refreshStatus("tools"); }
    Component.onCompleted: pageActivated()
}
