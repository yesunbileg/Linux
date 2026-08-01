import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    property var operation: ({})
    property bool open: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property var previousFocusItem: null
    property alias panelX: panel.x
    signal closeRequested
    signal cancelRequested
    signal dismissRequested

    anchors.fill: parent
    visible: opacity > 0
    opacity: open ? 1 : 0
    z: 90
    focus: open
    Keys.onEscapePressed: root.closeRequested()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: "Task details"

    function focusNext(backwards: bool): void {
        const controls = [closeButton, stopButton, dismissButton].filter(item => item.enabled && item.visible);
        if (!controls.length) return;
        let index = controls.indexOf(root.Window.window?.activeFocusItem);
        if (index < 0) index = backwards ? 0 : -1;
        index = (index + (backwards ? -1 : 1) + controls.length) % controls.length;
        controls[index].forceActiveFocus();
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.36); TapHandler { onTapped: root.closeRequested() } }

    GlassPanel {
        id: panel
        width: Math.min(460, Math.max(340, root.width * 0.36))
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.margins: DesignMetrics.space16
        depthLevel: 3
        contentPadding: DesignMetrics.space24
        x: root.open ? 0 : MotionTokens.translation(32)

        ColumnLayout {
            anchors.fill: parent
            spacing: DesignMetrics.space16
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: root.operation?.label ?? "Task"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold; elide: Text.ElideRight }
                VisualIconButton { id: closeButton; icon: "close"; label: "Close task details"; onClicked: root.closeRequested() }
            }
            StatusBadge { status: root.operation?.state === "error" ? "error" : root.operation?.state === "success" ? "success" : "active"; text: root.operation?.summary || root.operation?.stage || "Running" }
            Text { Layout.fillWidth: true; text: root.operation?.stepCount > 0 ? "Step " + root.operation.stepIndex + " of " + root.operation.stepCount : root.operation?.progressReliable ? Math.round(root.operation.progress) + "%" : "Progress is not numerically available"; wrapMode: Text.Wrap; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }
            Rectangle { Layout.fillWidth: true; Layout.fillHeight: true; radius: DesignMetrics.radiusSmallCard; color: ThemeRoles.surfaceLow; border.width: 1; border.color: ThemeRoles.outlineVariant; clip: true
                Flickable { anchors.fill: parent; anchors.margins: DesignMetrics.space12; contentWidth: width; contentHeight: logText.implicitHeight; Text { id: logText; width: parent.width; text: root.operation?.technicalLog || "No technical output"; wrapMode: Text.WrapAnywhere; color: ThemeRoles.textSecondary; font.family: "monospace"; font.pixelSize: DesignMetrics.technicalText } }
            }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: DesignMetrics.space12
                VisualActionButton { id: stopButton; visible: root.operation?.cancellable === true; text: "Stop task"; icon: "stop_circle"; kind: "danger"; onClicked: root.cancelRequested() }
                VisualActionButton { id: dismissButton; visible: root.operation?.cancellable !== true && ["success", "warning", "error", "cancelled"].includes(root.operation?.state); text: "Dismiss"; kind: "text"; onClicked: root.dismissRequested() }
            }
        }
    }

    onOpenChanged: {
        if (open) {
            previousFocusItem = root.Window.window?.activeFocusItem ?? null;
            Qt.callLater(closeButton.forceActiveFocus);
        } else {
            const target = previousFocusItem;
            previousFocusItem = null;
            if (target && typeof target.forceActiveFocus === "function")
                Qt.callLater(target.forceActiveFocus);
        }
    }

    Behavior on opacity { NumberAnimation { duration: MotionTokens.duration(MotionTokens.drawerMinimum); easing.type: MotionTokens.easingStandard } }
    Behavior on panelX { NumberAnimation { duration: MotionTokens.duration(MotionTokens.drawerMaximum); easing.type: MotionTokens.easingStandard } }
}
