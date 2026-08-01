import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root

    required property string icon
    property string label: icon
    property string kind: "text"
    property bool loading: false
    property bool success: false
    property bool error: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property int targetSize: DesignMetrics.targetPreferred
    signal clicked

    width: targetSize
    height: targetSize
    activeFocusOnTab: enabled && visible
    opacity: enabled ? 1 : 0.48
    scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : 1
    y: hover.hovered && enabled ? -MotionTokens.translation(MotionTokens.hoverLift) : 0

    Accessible.role: Accessible.Button
    Accessible.name: label
    Accessible.focusable: enabled
    Accessible.onPressAction: root.activate()

    function activate(): void {
        if (enabled && !loading)
            clicked();
    }

    Rectangle {
        anchors.fill: parent
        radius: DesignMetrics.pillRadius(height)
        color: root.kind === "primary" ? ThemeRoles.accent
             : root.kind === "danger" ? ThemeRoles.errorContainer
             : hover.hovered ? ThemeRoles.surfaceHighest : "transparent"
        border.width: root.activeFocus ? 2 : 0
        border.color: root.error ? ThemeRoles.error : ThemeRoles.accent
    }

    MaterialIcon {
        anchors.centerIn: parent
        text: root.loading ? "progress_activity" : root.success ? "check" : root.error ? "error" : root.icon
        color: root.kind === "primary" ? ThemeRoles.onAccent
             : root.kind === "danger" ? ThemeRoles.onErrorContainer
             : root.error ? ThemeRoles.error : ThemeRoles.textSecondary
        fontStyle: Tokens.font.icon.medium
        RotationAnimation on rotation {
            running: root.visible && root.loading && !root.reducedMotion
            from: 0; to: 360; duration: 900; loops: Animation.Infinite
        }
    }

    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled && !root.loading; onTapped: root.activate() }
    Keys.onPressed: event => {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && root.enabled) {
            root.activate(); event.accepted = true;
        }
    }
    Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
    Behavior on y { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
}
