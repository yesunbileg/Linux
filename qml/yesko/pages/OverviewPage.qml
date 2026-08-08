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
    title: "Home"

    function pageActivated(): void { backend.refreshSnapshot(); }

    readonly property var overview: backend.snapshotData.overview ?? ({})
    readonly property bool needsAttention: (backend.moduleData("battery").end_threshold ?? 80) !== 80 || backend.moduleData("network").health !== "pass"

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Overview" }
        InfoRow { first: true; label: "System health"; icon: "health_and_safety"; value: root.overview.health ?? "Loading…" }
        InfoRow { label: "Enabled integrations"; icon: "toggle_on"; value: String(root.overview.enabled_modules ?? "—") }
        InfoRow { label: "Running task"; icon: "pending_actions"; value: root.backend.busy ? root.backend.taskStage : "None" }
        InfoRow { label: "Last update check"; icon: "update"; value: root.overview.last_update ?? "Not checked" }
        InfoRow { last: true; label: "Last backup"; icon: "backup"; value: root.overview.last_backup ?? "No backup yet" }

        SectionHeader { visible: root.needsAttention; text: "Needs attention" }
        InfoRow {
            visible: root.needsAttention
            first: true
            last: true
            label: (root.backend.moduleData("battery").end_threshold ?? 80) !== 80 ? "Battery protection is disabled" : "Network status needs attention"
            subtext: (root.backend.moduleData("battery").end_threshold ?? 80) !== 80 ? "Open Power to choose Safe 80%." : "Open Network & Security to test DNS."
            icon: "warning"
            iconColour: Colours.palette.m3error
            value: "Review"
        }

        SectionHeader { text: "Quick actions" }
        ActionRow { last: true; actionEnabled: !root.backend.busy; label: "Safe 80% battery"; description: "Protect the battery with the saved safe limit"; icon: "battery_5_bar"; buttonText: "Choose Safe 80%"; dangerous: true; onTriggered: root.backend.requestConfirmation("battery", "safe", {}, true, "Restore 80% protection", "The saved safe charging thresholds will be restored.", "Battery threshold files.", "You can return to full mode from Power.") }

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
