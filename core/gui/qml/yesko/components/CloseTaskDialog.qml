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
    signal back
    readonly property bool pendingFlow: root.backend.authVisible || root.backend.confirmationVisible
    readonly property bool canStop: root.backend.operationCancellable && !root.backend.operationCritical
    anchors.fill: parent
    z: 110
    focus: visible
    Keys.onEscapePressed: root.back()

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }

    MouseArea { anchors.fill: parent }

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
                text: root.pendingFlow ? "Finish or cancel this request" : "A task is still running"
                horizontalAlignment: Text.AlignHCenter
                font: Tokens.font.title.large
            }
            StyledText {
                Layout.fillWidth: true
                text: root.backend.operationLabel + "\n\n" + (root.pendingFlow ? "Go back to finish authorization, or cancel the request and close." : "Run in background keeps this task running and reopens the window when it finishes.") + (!root.pendingFlow && root.canStop ? " You can also stop it safely." : !root.pendingFlow ? " This operation cannot be stopped safely." : "")
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                TextButton { visible: root.pendingFlow || root.canStop; text: root.pendingFlow ? "Cancel request and close" : "Stop task"; type: TextButton.Text; onClicked: root.stopAndClose() }
                TextButton { text: root.pendingFlow ? "Go back" : "Run in background"; type: TextButton.Filled; onClicked: root.continueTask() }
            }
        }
    }
}
