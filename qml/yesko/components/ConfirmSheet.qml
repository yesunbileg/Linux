import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.modules.yesko.design

Item {
    id: root
    property bool open: false
    property string title: "Confirm action"
    property string message: ""
    property string impact: ""
    property string recovery: ""
    property string confirmText: "Confirm"
    property string cancelText: "Cancel"
    property bool dangerous: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property var previousFocusItem: null
    property alias panelScale: panel.scale
    signal confirmed
    signal cancelled

    anchors.fill: parent
    visible: opacity > 0
    opacity: open ? 1 : 0
    z: 100
    focus: open
    Keys.onEscapePressed: root.cancelled()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: title

    function focusNext(backwards: bool): void {
        const controls = [cancelButton, confirmButton].filter(item => item.enabled && item.visible);
        let index = controls.indexOf(root.Window.window?.activeFocusItem);
        if (index < 0) index = backwards ? 0 : -1;
        index = (index + (backwards ? -1 : 1) + controls.length) % controls.length;
        controls[index].forceActiveFocus();
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }

    GlassPanel {
        id: panel
        anchors.centerIn: parent
        width: Math.min(620, Math.max(440, parent.width - DesignMetrics.space48 * 2))
        implicitHeight: content.implicitHeight + DesignMetrics.space48
        height: implicitHeight
        depthLevel: 3
        contentPadding: DesignMetrics.space24
        scale: root.open ? 1 : MotionTokens.scaleValue(MotionTokens.dialogStartScale)
        TapHandler { onTapped: eventPoint => eventPoint.accepted = true }

        ColumnLayout {
            id: content
            anchors.fill: parent
            spacing: DesignMetrics.space16
            Text { Layout.fillWidth: true; text: root.title; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
            Text { Layout.fillWidth: true; text: root.message; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }
            InlineMessage { Layout.fillWidth: true; visible: root.impact.length > 0; severity: root.dangerous ? "warning" : "information"; title: "What changes"; message: root.impact }
            InlineMessage { Layout.fillWidth: true; visible: root.recovery.length > 0; severity: "information"; title: "Recovery"; message: root.recovery }
            RowLayout { Layout.alignment: Qt.AlignRight; spacing: DesignMetrics.space12
                VisualActionButton { id: cancelButton; text: root.cancelText; kind: "text"; onClicked: root.cancelled() }
                VisualActionButton { id: confirmButton; text: root.confirmText; kind: root.dangerous ? "danger" : "primary"; onClicked: root.confirmed() }
            }
        }
    }

    onOpenChanged: {
        if (open) {
            previousFocusItem = root.Window.window?.activeFocusItem ?? null;
            Qt.callLater(cancelButton.forceActiveFocus);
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
