import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root
    required property var backend

    Layout.fillWidth: true
    visible: backend.output.length > 0 || backend.busy || backend.taskState !== "idle"
    color: Colours.tPalette.m3surfaceContainerHigh
    radius: Tokens.rounding.large
    implicitHeight: layout.implicitHeight + Tokens.padding.large * 2

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true

            LoadingIndicator {
                visible: root.backend.busy
                animated: visible
                implicitSize: 18
            }

            MaterialIcon {
                visible: !root.backend.busy
                text: root.backend.taskState === "error" ? "error" : root.backend.taskState === "cancelled" ? "cancel" : "check_circle"
                color: root.backend.taskState === "error" ? Colours.palette.m3error : Colours.palette.m3primary
                fontStyle: Tokens.font.icon.small
            }

            StyledText {
                Layout.fillWidth: true
                text: root.backend.busy ? "Working · " + root.backend.taskStage : root.backend.taskState
                font: Tokens.font.label.medium
            }

            TextButton {
                visible: root.backend.taskState === "loading"
                text: "Cancel"
                type: TextButton.Text
                onClicked: root.backend.cancelTask()
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.backend.output.length > 0
            text: root.backend.output
            wrapMode: Text.WrapAnywhere
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
    }
}
