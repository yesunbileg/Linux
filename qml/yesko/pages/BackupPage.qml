import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Backup & Recovery"

    readonly property var data: backend.moduleData("updates")
    readonly property var snapshots: data.snapshots ?? []
    readonly property bool loading: backend.statusModule !== "updates" && Object.keys(data).length === 0
    readonly property bool loadError: data.state === "error" || data.ok === false

    function pageActivated(): void { backend.refreshStatus("updates"); }

    function friendlyDate(value: var): string {
        const date = new Date(String(value ?? ""));
        if (isNaN(date.getTime())) return "Unknown date";
        return date.toLocaleDateString(undefined, { year: "numeric", month: "short", day: "numeric" }) + " · " + date.toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" });
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Create backup" }
        ActionRow {
            first: true; last: true
            label: "Back up current configuration"
            description: "Save Caelestia, Hyprland, and YESKO settings"
            icon: "backup"
            buttonText: "Create backup"
            primary: true
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runUpdateOperation("backup")
        }

        SectionHeader { text: "Latest backup" }
        InfoRow {
            first: true; last: true
            label: root.snapshots.length ? root.friendlyDate(root.snapshots[0].created_at) : "No backup yet"
            subtext: root.snapshots.length ? (root.snapshots[0].complete ? "Complete and ready to restore" : "Incomplete backup") : "Create a backup before making major changes"
            icon: root.snapshots.length && root.snapshots[0].complete ? "check_circle" : "backup"
            iconColour: root.snapshots.length && root.snapshots[0].complete ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
            value: root.snapshots.length ? Math.round(Number(root.snapshots[0].size_bytes ?? 0) / 1048576) + " MB" : "Empty"
        }

        SectionHeader { text: "Backup history" }
        CollectionStateContainer {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 240
            implicitHeight: 300
            state: root.loading ? CollectionStateContainer.Loading : root.loadError ? CollectionStateContainer.Error : root.snapshots.length === 0 ? CollectionStateContainer.Empty : CollectionStateContainer.Ready
            emptyTitle: "No backups yet"
            emptyText: "Create a backup to make recovery available."
            errorText: root.data.error ?? "Backup history could not be loaded."
            onRetry: root.backend.refreshStatus("updates")

            ListView {
                id: snapshotList
                anchors.fill: parent
                clip: true
                spacing: Tokens.spacing.extraSmall
                model: root.snapshots
                reuseItems: true
                cacheBuffer: 320
                delegate: ConnectedRect {
                    required property var modelData
                    width: snapshotList.width
                    implicitHeight: body.implicitHeight + Tokens.padding.medium * 2
                    RowLayout {
                        id: body
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        spacing: Tokens.spacing.medium
                        MaterialIcon { text: modelData.complete ? "history" : "error"; color: modelData.complete ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3error }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { Layout.fillWidth: true; text: root.friendlyDate(modelData.created_at); font: Tokens.font.body.small; elide: Text.ElideRight }
                            StyledText { Layout.fillWidth: true; text: (modelData.size_reliable ? Math.round(Number(modelData.size_bytes) / 1048576) + " MB" : "Size unavailable") + (modelData.complete ? " · Complete" : " · Incomplete"); color: Colours.palette.m3outline; font: Tokens.font.label.small; elide: Text.ElideRight }
                        }
                        TextButton {
                            text: "Restore"
                            type: TextButton.Tonal
                            enabled: modelData.complete && !root.backend.busy
                            onClicked: root.backend.requestConfirmation("updates", "rollback", { snapshot: modelData.path }, false,
                                "Restore this backup?", "A safety backup will be created before restoring " + root.friendlyDate(modelData.created_at) + ".",
                                "Caelestia, Hyprland, and YESKO integration settings.", "The safety backup remains available if you need to undo the restore.")
                        }
                    }
                }
                footer: StyledText {
                    width: snapshotList.width
                    visible: root.data.snapshot_truncated === true
                    text: "Showing the newest " + (root.data.snapshot_limit ?? 100) + " of " + (root.data.snapshot_total ?? root.snapshots.length) + " backups."
                    color: Colours.palette.m3onSurfaceVariant
                    topPadding: Tokens.padding.small
                    bottomPadding: Tokens.padding.small
                }
            }
        }

        OutputCard { backend: root.backend; moduleName: "updates"; successText: root.backend.lastResult?.action === "backup" ? "Backup created" : root.backend.lastResult?.action === "rollback" ? "Backup restored" : ""; failureText: root.backend.lastResult?.action === "rollback" ? "Backup could not be restored" : "Backup could not be created" }
    }

    Component.onCompleted: pageActivated()
}
