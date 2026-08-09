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
    title: "Maintenance"

    readonly property var data: backend.moduleData("updates")
    readonly property var versions: data.versions ?? ({})
    property bool repairExpanded
    property bool versionsExpanded

    function pageActivated(): void { backend.refreshStatus("updates"); }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Update readiness" }
        InfoRow {
            first: true; last: true
            label: root.data.compatibility?.ok ? "Ready to update" : "Check compatibility before updating"
            subtext: root.data.rollback_available ? "Recovery backup is available" : "Create a backup from Backup & Recovery first"
            icon: root.data.compatibility?.ok ? "check_circle" : "warning"
            iconColour: root.data.compatibility?.ok ? Colours.palette.m3primary : Colours.palette.m3error
            value: root.data.compatibility?.ok ? "Ready" : "Needs attention"
        }

        ActionRow {
            Layout.topMargin: Tokens.spacing.medium
            first: true; last: true
            label: "Update Caelestia"
            description: "Back up, update, restore YESKO integration, and verify"
            icon: "system_update"
            buttonText: "Update Caelestia"
            primary: true
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.requestConfirmation("updates", "run", {}, true,
                "Update Caelestia?", "YESKO will create a backup, update Caelestia, reapply its integration, and verify the result.",
                "Installed packages and managed configuration may change.", "The new backup is retained for recovery.", true)
        }

        OutputCard { backend: root.backend; moduleName: "updates"; pendingText: root.backend.operationProgressReliable ? "Updating Caelestia · " + Math.round(root.backend.operationProgress) + "%" : root.backend.taskStage ? "Updating Caelestia · " + root.backend.taskStage : "Updating Caelestia"; failureText: "Maintenance task failed" }

        SectionHeader { text: "Recovery" }
        ActionRow {
            first: true; last: true
            label: "Backup & Recovery"
            description: root.data.rollback_available ? "Backups are available to restore" : "Create your first recovery backup"
            icon: "backup"
            buttonText: "Open"
            actionEnabled: !root.backend.busy
            onTriggered: root.nState.currentPageIdx = PageRegistry.indexFor("backup")
        }

        TextButton {
            text: root.repairExpanded ? "Hide repair & diagnostics" : "Repair & diagnostics"
            type: TextButton.Text
            Layout.topMargin: Tokens.spacing.medium
            onClicked: root.repairExpanded = !root.repairExpanded
        }
        ColumnLayout {
            visible: root.repairExpanded
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2
            ActionRow { first: true; label: "Compatibility check"; description: "Verify Nexus and YESKO integration"; icon: "fact_check"; buttonText: "Check"; actionEnabled: !root.backend.busy; onTriggered: root.backend.runUpdateOperation("check") }
            ActionRow { label: "Reapply YESKO"; description: "Restore the managed overlay after an update"; icon: "extension"; buttonText: "Reapply"; actionEnabled: !root.backend.busy; onTriggered: root.backend.runUpdateOperation("reapply") }
            ActionRow { last: true; label: "System diagnostics"; description: "Check installed YESKO components"; icon: "health_and_safety"; buttonText: "Run"; actionEnabled: !root.backend.busy; onTriggered: root.backend.runTask("health", "full", {}) }
        }

        TextButton {
            text: root.versionsExpanded ? "Hide version details" : "Version details"
            type: TextButton.Text
            onClicked: root.versionsExpanded = !root.versionsExpanded
        }
        ColumnLayout {
            visible: root.versionsExpanded
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall / 2
            InfoRow { first: true; label: "Caelestia Shell"; icon: "widgets"; value: root.versions["caelestia-shell"] ?? "Unknown" }
            InfoRow { label: "Caelestia CLI"; icon: "terminal"; value: root.versions["caelestia-cli"] ?? "Unknown" }
            InfoRow { last: true; label: "Quickshell"; icon: "layers"; value: root.versions["quickshell-git"] ?? "Unknown" }
        }
    }

    Component.onCompleted: pageActivated()
}
