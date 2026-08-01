import QtQuick
import qs.modules.yesko.design

Rectangle {
    id: root
    property string text: ""
    property bool shown: false
    property int delay: 500
    property bool requested: false

    visible: opacity > 0 && text.length > 0
    opacity: shown ? 1 : 0
    implicitWidth: Math.min(320, label.implicitWidth + DesignMetrics.space16)
    implicitHeight: label.implicitHeight + DesignMetrics.space12
    radius: DesignMetrics.radiusSmall
    color: ThemeRoles.textPrimary
    z: 1200
    Accessible.role: Accessible.ToolTip
    Accessible.name: text

    Text { id: label; anchors.centerIn: parent; width: Math.min(296, implicitWidth); text: root.text; wrapMode: Text.Wrap; color: ThemeRoles.surface; font.pixelSize: DesignMetrics.labelText }
    Timer { interval: root.delay; running: root.requested && !root.shown; onTriggered: root.shown = true }
    onRequestedChanged: if (!requested) shown = false
    Behavior on opacity { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred) } }
}
