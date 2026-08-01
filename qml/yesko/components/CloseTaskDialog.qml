import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    required property var backend
    property alias panelScale: panel.scale
    property var previousFocusItem: null
    signal continueTask
    signal stopAndClose
    signal cancelDialog
    anchors.fill: parent
    z: 110
    opacity: root.visible ? 1 : 0
    focus: visible
    Keys.onEscapePressed: root.cancelDialog()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: "A task is still running"
    Accessible.description: backend.operationLabel

    function focusNext(backwards: bool): void {
        const controls = [keepButton, stopButton].filter(item => item.enabled && item.visible);
        let index = controls.indexOf(root.Window.window?.activeFocusItem);
        if (index < 0)
            index = backwards ? 0 : -1;
        index = (index + (backwards ? -1 : 1) + controls.length) % controls.length;
        controls[index].forceActiveFocus();
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }

    GlassPanel {
        id: panel
        anchors.centerIn: parent
        width: Math.min(parent.width - DesignMetrics.space48 * 2, 540)
        implicitHeight: body.implicitHeight + DesignMetrics.space48
        height: implicitHeight
        depthLevel: 3
        contentPadding: DesignMetrics.space24
        scale: root.visible ? 1 : MotionTokens.scaleValue(MotionTokens.dialogStartScale)
        TapHandler { onTapped: eventPoint => eventPoint.accepted = true }

        ColumnLayout {
            id: body
            anchors.fill: parent
            spacing: DesignMetrics.space16
            MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "pending_actions"; color: ThemeRoles.accent; fontStyle: Tokens.font.icon.large }
            Text { Layout.fillWidth: true; text: "A task is still running"; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText; font.weight: Font.DemiBold; Accessible.role: Accessible.Heading; Accessible.name: text }
            Text { Layout.fillWidth: true; text: root.backend.operationLabel + "\n\nKeep running in background hides this window and preserves the task. Stop task and close cancels it now."; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: DesignMetrics.space12
                VisualActionButton { id: stopButton; text: "Stop task and close"; kind: "danger"; onClicked: root.stopAndClose() }
                VisualActionButton { id: keepButton; text: "Keep running in background"; kind: "primary"; onClicked: root.continueTask() }
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
            previousFocusItem = root.Window.window?.activeFocusItem ?? null;
            Qt.callLater(() => keepButton.forceActiveFocus());
        } else {
            const target = previousFocusItem;
            previousFocusItem = null;
            if (target && typeof target.forceActiveFocus === "function")
                Qt.callLater(target.forceActiveFocus);
        }
    }

    Behavior on opacity { NumberAnimation { duration: MotionTokens.duration(MotionTokens.dialogMinimum); easing.type: MotionTokens.easingStandard } }
    Behavior on panelScale { NumberAnimation { duration: MotionTokens.duration(MotionTokens.dialogMaximum); easing.type: MotionTokens.easingStandard } }
}
