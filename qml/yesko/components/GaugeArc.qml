import QtQuick
import QtQuick.Shapes
import qs.modules.yesko.design

Item {
    id: root
    property real value: 0
    property real minimumValue: 0
    property real maximumValue: 100
    property real startAngle: -220
    property real sweepAngle: 260
    property real strokeWidth: 14
    property color trackColor: ThemeRoles.withAlpha(ThemeRoles.outlineVariant, 0.45)
    property color progressColor: ThemeRoles.accent
    property bool indeterminate: false
    property bool reducedMotion: MotionTokens.reducedMotion

    readonly property real normalizedValue: maximumValue === minimumValue ? 0 : Math.max(0, Math.min(1, (value - minimumValue) / (maximumValue - minimumValue)))
    readonly property real effectiveStart: indeterminate ? startAngle + spinnerRotation : startAngle
    readonly property real effectiveSweep: indeterminate ? 76 : sweepAngle * normalizedValue
    property real spinnerRotation: 0

    Shape {
        anchors.fill: parent
        layer.enabled: true
        ShapePath {
            strokeColor: root.trackColor
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: Math.max(0, (root.width - root.strokeWidth) / 2)
                radiusY: Math.max(0, (root.height - root.strokeWidth) / 2)
                startAngle: root.startAngle
                sweepAngle: root.sweepAngle
            }
        }
        ShapePath {
            strokeColor: root.progressColor
            strokeWidth: root.strokeWidth
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: Math.max(0, (root.width - root.strokeWidth) / 2)
                radiusY: Math.max(0, (root.height - root.strokeWidth) / 2)
                startAngle: root.effectiveStart
                sweepAngle: root.effectiveSweep
            }
        }
    }

    NumberAnimation on spinnerRotation {
        running: root.visible && root.indeterminate && !root.reducedMotion
        from: 0; to: 360; duration: 1200; loops: Animation.Infinite
    }
}
