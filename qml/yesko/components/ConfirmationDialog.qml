import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root
    required property var backend
    anchors.fill: parent
    z: 105
    focus: visible
    Keys.onEscapePressed: root.backend.cancelConfirmation()

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }

    StyledRect {
        anchors.centerIn: parent
        width: Math.min(parent.width - Tokens.padding.extraLarge * 2, 520)
        implicitHeight: body.implicitHeight + Tokens.padding.extraLarge * 2
        radius: Tokens.rounding.extraLarge
        color: Colours.tPalette.m3surfaceContainerHigh
        border.width: 1
        border.color: Colours.palette.m3error

        ColumnLayout {
            id: body
            anchors.fill: parent
            anchors.margins: Tokens.padding.extraLarge
            spacing: Tokens.spacing.medium

            MaterialIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "warning"
                color: Colours.palette.m3error
                fontStyle: Tokens.font.icon.extraLarge
            }
            StyledText {
                Layout.fillWidth: true
                text: root.backend.confirmationTitle
                horizontalAlignment: Text.AlignHCenter
                font: Tokens.font.title.large
            }
            StyledText { Layout.fillWidth: true; text: root.backend.confirmationText; wrapMode: Text.Wrap; font: Tokens.font.body.large }
            StyledText { Layout.fillWidth: true; text: "What changes:\n" + root.backend.confirmationImpact; wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.body.small }
            StyledText { Layout.fillWidth: true; text: "Recovery:\n" + root.backend.confirmationRollback; wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.body.small }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                TextButton { text: "Cancel"; type: TextButton.Text; onClicked: root.backend.cancelConfirmation() }
                TextButton { text: "Confirm"; type: TextButton.Filled; onClicked: root.backend.confirmAction() }
            }
        }
    }
}
