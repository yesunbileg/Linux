import QtQuick
import qs.modules.yesko.design

Rectangle {
    id: root
    required property Item target
    property int thickness: 2
    property real ringRadius: DesignMetrics.radiusControl + thickness
    property color ringColour: ThemeRoles.accent

    anchors.fill: target
    anchors.margins: -thickness - DesignMetrics.space2
    radius: ringRadius
    color: "transparent"
    border.width: thickness
    border.color: ringColour
    visible: target.activeFocus
    z: 1000
}
