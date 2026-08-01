import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Rectangle {
    id: root
    property string severity: "information" // information, success, warning, error
    property string title: ""
    property string message: ""
    property string actionText: ""
    signal actionTriggered

    implicitHeight: row.implicitHeight + DesignMetrics.space24
    radius: DesignMetrics.radiusSmallCard
    color: severity === "success" ? ThemeRoles.successContainer
         : severity === "warning" ? ThemeRoles.warningContainer
         : severity === "error" ? ThemeRoles.errorContainer
         : ThemeRoles.informationContainer
    border.width: 1
    border.color: severity === "success" ? ThemeRoles.success
                : severity === "warning" ? ThemeRoles.warning
                : severity === "error" ? ThemeRoles.error
                : ThemeRoles.information
    Accessible.role: Accessible.StaticText
    Accessible.name: title + ". " + message

    RowLayout {
        id: row
        anchors.fill: parent
        anchors.margins: DesignMetrics.space12
        spacing: DesignMetrics.space12
        MaterialIcon { text: root.severity === "success" ? "check_circle" : root.severity === "warning" ? "warning" : root.severity === "error" ? "error" : "info"; color: root.severity === "success" ? ThemeRoles.success : root.severity === "warning" ? ThemeRoles.warning : root.severity === "error" ? ThemeRoles.error : ThemeRoles.information; fontStyle: Tokens.font.icon.medium }
        ColumnLayout { Layout.fillWidth: true; spacing: DesignMetrics.space2
            Text { Layout.fillWidth: true; visible: root.title.length > 0; text: root.title; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
            Text { Layout.fillWidth: true; text: root.message; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.secondaryText; wrapMode: Text.Wrap }
        }
        VisualActionButton { visible: root.actionText.length > 0; text: root.actionText; kind: "text"; minimumButtonWidth: 76; onClicked: root.actionTriggered() }
    }
}
