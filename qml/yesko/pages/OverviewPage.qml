import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "YESKO Control Center"

    readonly property var overview: backend.snapshotData.overview ?? ({})

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        StyledText {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.large
            text: "A quiet control surface for the tools already installed on this system."
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.large
            wrapMode: Text.Wrap
        }

        SectionHeader { first: true; text: "Overview" }
        InfoRow { first: true; label: "System health"; icon: "health_and_safety"; value: root.overview.health ?? "Loading…" }
        InfoRow { label: "Enabled integrations"; icon: "toggle_on"; value: String(root.overview.enabled_modules ?? "—") }
        InfoRow { label: "Running task"; icon: "pending_actions"; value: root.backend.busy ? root.backend.taskStage : "None" }
        InfoRow { label: "Last update check"; icon: "update"; value: root.overview.last_update ?? "Not checked" }
        InfoRow { last: true; label: "Last backup"; icon: "backup"; value: root.overview.last_backup ?? "No backup yet" }

        SectionHeader { text: "Control Center" }
        InfoRow { first: true; label: "Refresh policy"; icon: "refresh"; value: "Open / manual / after action" }
        InfoRow { label: "Background polling"; icon: "timer_off"; value: "None" }
        InfoRow { last: true; label: "Terminal fallback"; icon: "terminal"; value: "yesko unchanged" }

        ActionRow {
            Layout.topMargin: Tokens.spacing.large
            first: true
            last: true
            label: "Refresh all status"
            description: "Take a new one-shot snapshot"
            icon: "refresh"
            buttonText: "Refresh"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.refreshSnapshot()
        }
    }
}
