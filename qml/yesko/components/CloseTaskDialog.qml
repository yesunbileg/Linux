import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root
    required property var backend
    signal continueTask
    signal stopAndClose
    anchors.fill: parent
    z: 110
    focus: visible
    Keys.onEscapePressed: root.stopAndClose()

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }

    StyledRect {
        anchors.centerIn: parent
        width: Math.min(parent.width - Tokens.padding.extraLarge * 2, 480)
        implicitHeight: body.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3outlineVariant

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.large

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "pending_actions"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.extraLarge
            }
            StyledText {
                Layout.fillWidth: true
                text: "A task is still running"
                horizontalAlignment: Text.AlignHCenter
                font: Tokens.font.title.large
            }
            StyledText {
                Layout.fillWidth: true
                text: root.backend.operationLabel + "\n\nContinue task keeps it running and reopens this window when it finishes. Stop and close cancels it now."
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                TextButton { visible: root.backend.taskCancellable; text: "Stop and close"; type: TextButton.Text; onClicked: root.stopAndClose() }
                TextButton { text: "Continue task"; type: TextButton.Filled; onClicked: root.continueTask() }
            }
        }
    }
}
