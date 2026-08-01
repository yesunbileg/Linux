import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Home"
    readonly property var overview: backend.snapshotData.overview ?? ({})
    readonly property var battery: backend.moduleData("battery")
    readonly property var network: backend.moduleData("network")
    readonly property var updates: backend.moduleData("updates")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        StyledText { Layout.fillWidth: true; text: "YESKO Control Center"; font: Tokens.font.headline.medium }
        GridLayout {
            Layout.fillWidth: true
            columns: width > 900 ? 3 : 2
            rowSpacing: Tokens.spacing.medium
            columnSpacing: Tokens.spacing.medium

            StyledRect {
                Layout.rowSpan: 2
                Layout.fillWidth: true
                Layout.fillHeight: true
                implicitHeight: 260
                radius: Tokens.rounding.extraLarge
                color: Colours.palette.m3primaryContainer
                MaterialIcon { anchors.centerIn: parent; text: "health_and_safety"; color: Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge }
                StyledText { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Tokens.padding.large; text: overview.health ?? "Checking system health"; color: Colours.palette.m3onPrimaryContainer; font: Tokens.font.title.medium }
            }
            InfoRow { label: "Battery"; icon: "battery_charging_full"; value: (battery.capacity ?? "—") + (battery.capacity !== undefined ? "% · " : "") + (battery.mode ?? "Unknown") }
            InfoRow { label: "DNS"; icon: "dns"; value: network.dns?.summary ?? "Checking" }
            InfoRow { label: "Updates"; icon: "system_update"; value: updates.compatibility?.ok ? "Ready" : "Needs attention" }
            InfoRow { label: "Backup"; icon: "backup"; value: updates.last_complete_backup ? "Available" : "Not created" }
        }

        StyledText { visible: backend.busy; Layout.fillWidth: true; text: backend.taskSummary || "Task running"; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap }
        RowLayout {
            Layout.fillWidth: true
            TextButton { text: "Safe 80%"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: backend.requestConfirmation("battery", "safe", {}, true, "Restore Safe 80%", "Battery protection returns to the saved 80% limit.", "Battery threshold policy.", "Choose another mode on Power.") }
            TextButton { text: "Test DNS"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: backend.runAction("network", "dns_check", {}) }
            TextButton { text: "Open lyrics"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: backend.runAction("media", "show", {}) }
            TextButton { text: "New download"; type: TextButton.Filled; enabled: !backend.busy; onClicked: root.nState.currentPageIdx = 2 }
        }
        OutputCard { moduleName: "overview"; backend: backend }
    }
    Component.onCompleted: backend.refreshSnapshot()
}
