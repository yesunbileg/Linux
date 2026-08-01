import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Backup & Recovery"
    readonly property var data: backend.moduleData("updates")
    property var selectedBackup: null

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            StyledText { Layout.fillWidth: true; text: "Recovery"; font: Tokens.font.title.medium }
            TextButton { text: "Create backup"; type: TextButton.Filled; enabled: !backend.busy; onClicked: backend.runUpdateOperation("backup") }
        }
        StyledRect {
            Layout.fillWidth: true
            implicitHeight: 104
            radius: Tokens.rounding.large
            color: Colours.palette.m3primaryContainer
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                StyledText { text: "Before restore"; font: Tokens.font.title.small }
                StyledText { Layout.fillWidth: true; text: "YESKO creates a safety snapshot of the current state before replacing anything."; wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant }
            }
        }
        VerticalFadeFlickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: list.implicitHeight
            ColumnLayout {
                id: list
                width: parent.width
                spacing: Tokens.spacing.small
                Repeater {
                    model: data.snapshots ?? []
                    delegate: StyledRect {
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: card.implicitHeight + Tokens.padding.large * 2
                        radius: Tokens.rounding.large
                        color: root.selectedBackup?.id === modelData.id ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                        ColumnLayout {
                            id: card
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            RowLayout {
                                Layout.fillWidth: true
                                StyledText { Layout.fillWidth: true; text: modelData.created_at ?? "Unknown date"; font: Tokens.font.title.small }
                                StyledText { text: modelData.complete ? "Complete" : "Incomplete"; color: modelData.complete ? Colours.palette.m3primary : Colours.palette.m3error }
                            }
                            StyledText { text: modelData.category_summary?.join(" · ") || "YESKO configuration"; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap; Layout.fillWidth: true }
                            RowLayout {
                                TextButton { text: "Select"; type: TextButton.Tonal; enabled: modelData.complete && !backend.busy; onClicked: root.selectedBackup = modelData }
                                TextButton {
                                    text: "Restore"
                                    type: TextButton.Text
                                    enabled: modelData.complete && !backend.busy
                                    onClicked: {
                                        root.selectedBackup = modelData
                                        backend.requestConfirmation("updates", "rollback", { snapshot: modelData.path }, false,
                                            "Restore backup?", "Backup from " + (modelData.created_at ?? "the selected date") + " will be restored after a safety snapshot is created.",
                                            "The selected configuration groups and current system state.",
                                            "The new safety snapshot remains available if you need to return.")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        OutputCard { backend: backend; moduleName: "updates" }
    }
    Component.onCompleted: backend.refreshStatus("updates")
}
