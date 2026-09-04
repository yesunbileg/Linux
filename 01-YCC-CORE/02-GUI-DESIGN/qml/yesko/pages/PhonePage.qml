pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Phone"
    isSubPage: false

    readonly property var phoneData: backend.moduleData("phone")
    readonly property var tools: phoneData.tools ?? phoneData.data?.tools ?? ({})

    function openPhone(mode: string): void {
        backend.runAction("phone", "open", { mode: mode });
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Phone control" }

        ActionRow {
            first: true
            label: "Phone 1"
            description: "USB OTG mouse + keyboard · no ADB, no screen mirror"
            icon: "usb"
            buttonText: "Open"
            actionEnabled: !root.backend.busy && root.tools.scrcpy !== false
            onTriggered: root.openPhone("1")
        }

        ActionRow {
            label: "Phone 2"
            description: "Prepare Wi-Fi ADB only · no screen mirror"
            icon: "wifi_tethering"
            buttonText: "Connect"
            actionEnabled: !root.backend.busy && root.tools.adb !== false
            onTriggered: root.openPhone("2")
        }

        ActionRow {
            label: "Phone 3"
            description: "Wi-Fi screen mirror + control · reconnect after a live session"
            icon: "screen_share"
            buttonText: "Open"
            actionEnabled: !root.backend.busy && root.tools.adb !== false && root.tools.scrcpy !== false
            onTriggered: root.openPhone("3")
        }

        ActionRow {
            last: true
            label: "Phone 4"
            description: "Fixed Wi-Fi endpoint · phone audio stays on phone"
            icon: "phonelink"
            buttonText: "Open"
            actionEnabled: !root.backend.busy && root.tools.adb !== false && root.tools.scrcpy !== false && root.tools.wpctl !== false
            onTriggered: root.openPhone("4")
        }

        OutputCard {
            backend: root.backend
            moduleName: "phone"
            pendingText: "Starting phone mode"
            successText: "Phone mode started"
            failureText: "Phone mode could not start"
        }
    }

    Component.onCompleted: root.backend.refreshStatus("phone")
}
