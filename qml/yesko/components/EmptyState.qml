import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    property string icon: "inbox"
    property string title: "Nothing here"
    property string message: ""
    property string actionText: ""
    signal actionTriggered
    implicitHeight: content.implicitHeight + DesignMetrics.space32

    Accessible.role: Accessible.StaticText
    Accessible.name: title + ". " + message

    ColumnLayout {
        id: content
        anchors.centerIn: parent
        width: Math.min(parent.width, 360)
        spacing: DesignMetrics.space12
        MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: root.icon; color: ThemeRoles.textSecondary; fontStyle: Tokens.font.icon.large }
        Text { Layout.fillWidth: true; text: root.title; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
        Text { Layout.fillWidth: true; visible: root.message.length > 0; text: root.message; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }
        VisualActionButton { Layout.alignment: Qt.AlignHCenter; visible: root.actionText.length > 0; text: root.actionText; kind: "tonal"; onClicked: root.actionTriggered() }
    }
}
