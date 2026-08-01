import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    property string icon: "circle"
    property string label: "Status"
    property string status: "neutral"
    property bool selected: false
    property bool pulsing: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property int nodeSize: 64
    signal clicked

    width: nodeSize
    height: nodeSize
    activeFocusOnTab: enabled && visible
    scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : hover.hovered ? MotionTokens.scaleValue(1.03) : 1

    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.description: status
    Accessible.focusable: enabled
    Accessible.onPressAction: root.activate()

    function activate(): void { if (enabled) clicked(); }

    Rectangle {
        id: halo
        anchors.centerIn: parent
        width: parent.width + DesignMetrics.space12
        height: width
        radius: width / 2
        color: root.status === "error" ? ThemeRoles.errorGlow
             : root.status === "warning" ? ThemeRoles.warningGlow
             : root.status === "success" ? ThemeRoles.withAlpha(ThemeRoles.success, 0.14)
             : ThemeRoles.selectedGlow
        opacity: root.pulsing ? 0.9 : 0.42
        SequentialAnimation on scale {
            running: root.visible && root.pulsing && !root.reducedMotion
            loops: Animation.Infinite
            NumberAnimation { to: 1.08; duration: 700; easing.type: MotionTokens.easingStandard }
            NumberAnimation { to: 1.0; duration: 700; easing.type: MotionTokens.easingStandard }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: root.selected ? ThemeRoles.accentContainer : ThemeRoles.surfaceHigh
        border.width: root.activeFocus ? 2 : 1
        border.color: root.status === "error" ? ThemeRoles.error
                    : root.status === "warning" ? ThemeRoles.warning
                    : root.status === "success" ? ThemeRoles.success
                    : root.selected ? ThemeRoles.accent
                    : ThemeRoles.outlineVariant

        MaterialIcon {
            anchors.centerIn: parent
            text: root.icon
            color: root.selected ? ThemeRoles.onAccentContainer : ThemeRoles.textPrimary
            fontStyle: Tokens.font.icon.large
        }
    }

    Rectangle {
        width: 9; height: 9; radius: 5
        anchors.right: parent.right
        anchors.top: parent.top
        color: root.status === "error" ? ThemeRoles.error
             : root.status === "warning" ? ThemeRoles.warning
             : root.status === "success" ? ThemeRoles.success
             : root.status === "active" ? ThemeRoles.accent
             : "transparent"
        visible: color.a > 0
    }


    Tooltip {
        requested: hover.hovered || root.activeFocus
        text: root.label
        anchors.top: parent.bottom
        anchors.topMargin: DesignMetrics.space8
        anchors.horizontalCenter: parent.horizontalCenter
    }

    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled; onTapped: root.activate() }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            root.activate(); event.accepted = true;
        }
    }
    Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
}
