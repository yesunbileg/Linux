import QtQuick
import QtQuick.Layouts
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    default property alias content: contentColumn.data
    property string title: "Advanced"
    property bool expanded: false
    signal toggled(bool expanded)

    implicitHeight: header.height + (expanded ? contentColumn.implicitHeight + DesignMetrics.space16 : 0)
    clip: true
    Accessible.role: Accessible.Pane
    Accessible.name: title
    Accessible.description: expanded ? "Advanced options expanded" : "Advanced options collapsed"

    VisualActionButton {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        height: 48
        text: root.title
        icon: root.expanded ? "expand_less" : "expand_more"
        kind: "text"
        accessibleDescription: root.expanded ? "Collapse advanced options" : "Expand advanced options"
        onClicked: { root.expanded = !root.expanded; root.toggled(root.expanded); }
    }

    Column {
        id: contentColumn
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: header.bottom
        anchors.topMargin: DesignMetrics.space16
        spacing: DesignMetrics.space12
        visible: root.expanded
        opacity: root.expanded ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: MotionTokens.duration(MotionTokens.toggleMinimum)
                easing.type: MotionTokens.easingStandard
            }
        }
    }

    Behavior on implicitHeight {
        NumberAnimation {
            duration: MotionTokens.duration(MotionTokens.toggleMaximum)
            easing.type: MotionTokens.easingStandard
        }
    }
}
