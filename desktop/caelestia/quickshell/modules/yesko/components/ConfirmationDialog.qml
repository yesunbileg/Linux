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
    readonly property string actionVerb: {
        const action = root.backend.pendingAction;
        if (action === "dns_on") return "Enable DNS";
        if (action === "dns_off") return "Disable DNS";
        if (action === "rollback") return "Restore backup";
        if (action === "snippet_delete") return "Delete hotkey";
        if (action === "forget") return "Forget device";
        if (action === "run") return "Update Caelestia";
        return "Continue";
    }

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
                color: Colours.palette.m3onSurface
                opacity: 1
                horizontalAlignment: Text.AlignHCenter
                font: Tokens.font.title.large
            }
            StyledText { Layout.fillWidth: true; text: root.backend.confirmationText || "Review this action before continuing."; wrapMode: Text.Wrap; color: Colours.palette.m3onSurface; opacity: 1; font: Tokens.font.body.large }
            StyledText { Layout.fillWidth: true; text: "What changes:\n" + (root.backend.confirmationImpact || "System settings may change."); wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant; opacity: 1; font: Tokens.font.body.small }
            StyledText { Layout.fillWidth: true; text: "Recovery:\n" + (root.backend.confirmationRollback || "Review the backup and rollback options before confirming."); wrapMode: Text.Wrap; color: Colours.palette.m3onSurfaceVariant; opacity: 1; font: Tokens.font.body.small }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                TextButton { text: "Cancel"; type: TextButton.Text; onClicked: root.backend.cancelConfirmation() }
                TextButton { text: root.actionVerb; type: TextButton.Filled; onClicked: root.backend.confirmAction() }
            }
        }
    }
}
