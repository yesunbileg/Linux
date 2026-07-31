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
    title: "Caelestia & Updates"

    readonly property var data: backend.moduleData("updates")
    readonly property var versions: data.versions ?? ({})

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Installed packages" }
        InfoRow { first: true; label: "Caelestia Shell"; icon: "widgets"; value: root.versions["caelestia-shell"] ?? "Unknown" }
        InfoRow { label: "Caelestia CLI"; icon: "terminal"; value: root.versions["caelestia-cli"] ?? "Unknown" }
        InfoRow { last: true; label: "Quickshell"; icon: "layers"; value: root.versions["quickshell-git"] ?? "Unknown" }

        SectionHeader { text: "Custom layer" }
        InfoRow { first: true; label: "Compatibility"; icon: root.data.compatibility?.ok ? "check_circle" : "error"; value: root.data.compatibility?.ok ? "Compatible" : "Needs attention" }
        InfoRow { label: "Last backup"; icon: "backup"; value: root.data.last_backup ?? "No backup yet" }
        InfoRow { last: true; label: "Rollback"; icon: "restore"; value: root.data.rollback_available ? "Available" : "Unavailable" }

        SectionHeader { text: "Update workflow" }
        ActionRow {
            first: true
            label: "Compatibility preflight"
            description: "Check Nexus components and overlay anchors"
            icon: "fact_check"
            buttonText: "Check"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runUpdateOperation("check")
        }
        ActionRow {
            label: "Reapply YESKO overlay"
            description: "Restore QML, singleton IPC and Super+Y after an update"
            icon: "extension"
            buttonText: "Reapply"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runUpdateOperation("reapply")
        }
        ActionRow {
            label: "Full GUI update"
            description: "Snapshot, update, reapply and verify"
            icon: "system_update"
            buttonText: "Authorize"
            actionEnabled: !root.backend.busy
            dangerous: true
            onTriggered: root.backend.requestConfirmation("updates", "run", {}, true, "Run Caelestia update", "YESKO will snapshot the custom layer, update Caelestia, reapply the overlay, and run compatibility checks.", "Package versions, managed configuration, and the custom overlay may change.", "The snapshot is retained for rollback.", true)
        }
        ActionRow {
            last: true
            label: "Rollback latest update"
            description: "Restore the latest complete custom-layer snapshot"
            icon: "settings_backup_restore"
            buttonText: "Rollback"
            dangerous: true
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.requestConfirmation("updates", "rollback", {}, false, "Rollback latest update", "Restore the latest complete custom-layer snapshot.", "Managed Caelestia, Hyprland integration, manifests, and runtime state from the snapshot.", "The current state is preserved until another snapshot is created.")
        }

        OutputCard { backend: root.backend }
    }

    Component.onCompleted: backend.refreshStatus("updates")
}
