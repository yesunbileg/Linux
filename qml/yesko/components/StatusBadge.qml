import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Rectangle {
    id: root
    property string status: "neutral" // neutral, active, success, warning, error
    property string text: ""
    property string icon: ""

    implicitWidth: row.implicitWidth + DesignMetrics.space16
    implicitHeight: Math.max(28, row.implicitHeight + DesignMetrics.space8)
    radius: DesignMetrics.pillRadius(height)
    color: status === "success" ? ThemeRoles.successContainer
         : status === "warning" ? ThemeRoles.warningContainer
         : status === "error" ? ThemeRoles.errorContainer
         : status === "active" ? ThemeRoles.accentContainer
         : ThemeRoles.surfaceHighest
    border.width: 1
    border.color: status === "success" ? ThemeRoles.success
                : status === "warning" ? ThemeRoles.warning
                : status === "error" ? ThemeRoles.error
                : status === "active" ? ThemeRoles.accent
                : ThemeRoles.outlineVariant

    Row {
        id: row
        anchors.centerIn: parent
        spacing: DesignMetrics.space6
        MaterialIcon {
            visible: root.icon.length > 0
            text: root.icon
            color: label.color
            fontStyle: Tokens.font.icon.medium
        }
        Text {
            id: label
            text: root.text
            color: root.status === "success" ? ThemeRoles.onSuccessContainer
                 : root.status === "warning" ? ThemeRoles.onWarningContainer
                 : root.status === "error" ? ThemeRoles.onErrorContainer
                 : root.status === "active" ? ThemeRoles.onAccentContainer
                 : ThemeRoles.textSecondary
            font.pixelSize: DesignMetrics.labelText
            font.weight: Font.DemiBold
        }
    }
}
