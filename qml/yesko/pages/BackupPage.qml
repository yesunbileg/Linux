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

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.medium

        SectionHeader { first: true; text: "Recovery" }
        ActionRow {
            first: true
            label: "Create backup"
            description: "Save Caelestia, Hyprland and YESKO settings"
            icon: "backup"
            buttonText: "Create backup"
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runUpdateOperation("backup")
        }
        InfoRow {
            last: true
            label: "Latest complete backup"
            icon: root.data.rollback_available ? "restore" : "error"
            value: root.data.rollback_available ? "Available" : "None"
        }

        SectionHeader { text: "Saved backups" }
        ListView {
            id: snapshotList
            Layout.fillWidth: true
            Layout.fillHeight: true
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
                    spacing: Tokens.spacing.medium
                    MaterialIcon {
                        text: modelData.complete ? "check_circle" : "error"
                        color: modelData.complete ? Colours.palette.m3primary : Colours.palette.m3error
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        StyledText { Layout.fillWidth: true; text: modelData.id ?? "Backup"; elide: Text.ElideRight }
                        StyledText {
                            Layout.fillWidth: true
                            color: Colours.palette.m3onSurfaceVariant
                            text: (modelData.created_at ?? "Unknown date") + " · " + (modelData.size_reliable ? Math.round(Number(modelData.size_bytes) / 1048576) + " MB" : "size unknown")
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            color: Colours.palette.m3onSurfaceVariant
                            text: Object.keys(modelData.categories ?? {}).join(" · ") || "Configuration backup"
                            elide: Text.ElideRight
                        }
                    }
                    TextButton {
                        text: "Restore"
                        type: TextButton.Tonal
                        enabled: modelData.complete && !root.backend.busy
                        onClicked: root.backend.requestConfirmation(
                            "updates", "rollback", { snapshot: modelData.path }, false,
                            "Restore " + (modelData.id ?? "backup") + "?",
                            "YESKO will create a safety backup first, then restore the selected configuration.",
                            "Caelestia, Hyprland and YESKO integration settings.",
                            "The safety backup can be restored if this recovery is not suitable.")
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

            Text {
                anchors.centerIn: parent
                visible: root.snapshots.length === 0
                text: "No backups found."
                color: Colours.palette.m3onSurfaceVariant
            }
        }

        OutputCard { backend: root.backend; moduleName: "updates" }
    }

    function pageActivated(): void { root.backend.refreshStatus("updates"); }
    Component.onCompleted: pageActivated()
}
