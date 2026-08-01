import QtQuick
import qs.modules.yesko.design

Rectangle {
    id: root
    property bool reducedMotion: MotionTokens.reducedMotion
    property real shimmerPosition: -1
    radius: DesignMetrics.radiusSmall
    color: ThemeRoles.surfaceHigh
    clip: true

    Rectangle {
        width: parent.width * 0.42
        height: parent.height * 1.8
        y: -parent.height * 0.4
        x: root.shimmerPosition * (parent.width + width) - width
        rotation: 12
        color: ThemeRoles.withAlpha(ThemeRoles.textPrimary, 0.08)
    }

    NumberAnimation on shimmerPosition {
        running: root.visible && !root.reducedMotion
        from: -0.1; to: 1.1; duration: 1300; loops: Animation.Infinite
    }
}
