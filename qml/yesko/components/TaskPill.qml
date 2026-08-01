import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    property var operation: ({})
    property bool expanded: false
    property bool reducedMotion: MotionTokens.reducedMotion
    signal clicked

    readonly property string operationState: operation?.state ?? "idle"
    readonly property bool running: ["waiting", "auth", "confirming", "running"].includes(operationState)
    readonly property string displayText: {
        if (operation?.progressReliable === true && Number(operation.progress) >= 0)
            return Math.round(Number(operation.progress)) + "%";
        if (Number(operation?.stepCount ?? 0) > 0)
            return Number(operation.stepIndex ?? 0) + "/" + Number(operation.stepCount);
        if (operationState === "success") return "Done";
        if (operationState === "error") return "Failed";
        if (operationState === "cancelled") return "Cancelled";
        return operation?.stage || "Working";
    }
    readonly property string displayIcon: operationState === "success" ? "check"
                                                   : operationState === "error" ? "error"
                                                   : operationState === "cancelled" ? "cancel"
                                                   : operation?.kind === "task" ? "download"
                                                   : "progress_activity"

    implicitWidth: Math.max(72, Math.min(360, row.implicitWidth + DesignMetrics.space24))
    implicitHeight: 40
    activeFocusOnTab: visible
    scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : 1

    Accessible.role: Accessible.Button
    Accessible.name: (operation?.label ?? "Task") + ", " + displayText
    Accessible.focusable: true
    Accessible.onPressAction: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: DesignMetrics.pillRadius(height)
        color: root.operationState === "error" ? ThemeRoles.errorContainer
             : root.operationState === "success" ? ThemeRoles.successContainer
             : ThemeRoles.surfaceHigh
        border.width: root.activeFocus ? 2 : 1
        border.color: root.operationState === "error" ? ThemeRoles.error
                    : root.operationState === "success" ? ThemeRoles.success
                    : ThemeRoles.outlineVariant
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: DesignMetrics.space8
        MaterialIcon {
            text: root.displayIcon
            color: root.operationState === "error" ? ThemeRoles.onErrorContainer
                 : root.operationState === "success" ? ThemeRoles.onSuccessContainer
                 : ThemeRoles.accent
            fontStyle: Tokens.font.icon.medium
            RotationAnimation on rotation {
                running: root.visible && root.running && !root.reducedMotion
                from: 0; to: 360; duration: 1000; loops: Animation.Infinite
            }
        }
        Text {
            text: root.displayText
            color: root.operationState === "error" ? ThemeRoles.onErrorContainer
                 : root.operationState === "success" ? ThemeRoles.onSuccessContainer
                 : ThemeRoles.textPrimary
            font.pixelSize: DesignMetrics.labelText
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    TapHandler { id: tap; onTapped: root.clicked() }
    Keys.onPressed: event => { if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { root.clicked(); event.accepted = true; } }
    Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
}
