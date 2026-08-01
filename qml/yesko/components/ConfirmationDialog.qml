import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.components
import qs.components.controls
import Caelestia.Config
import qs.modules.yesko.design

Item {
    id: root
    required property var backend
    property alias panelScale: panel.scale
    property var previousFocusItem: null
    anchors.fill: parent
    z: 105
    visible: opacity > 0
    opacity: backend.confirmationVisible ? 1 : 0
    focus: backend.confirmationVisible
    Keys.onEscapePressed: root.backend.cancelConfirmation()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: backend.confirmationTitle || "Confirm action"
    Accessible.description: backend.confirmationText

    function focusNext(backwards: bool): void {
        const controls = [cancelButton, confirmButton].filter(item => item.enabled && item.visible);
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
        width: Math.min(parent.width - DesignMetrics.space48 * 2, DesignMetrics.responsiveValue(440, 540, 620, parent.width, parent.height))
        implicitHeight: content.implicitHeight + DesignMetrics.space48
        height: implicitHeight
        depthLevel: 3
        contentPadding: DesignMetrics.space24
        scale: root.backend.confirmationVisible ? 1 : MotionTokens.scaleValue(MotionTokens.dialogStartScale)
        TapHandler { onTapped: eventPoint => eventPoint.accepted = true }

        ColumnLayout {
            id: content
            anchors.fill: parent
            spacing: DesignMetrics.space16
            MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "warning"; color: ThemeRoles.warning; fontStyle: Tokens.font.icon.large }
            Text { Layout.fillWidth: true; text: root.backend.confirmationTitle || "Confirm action"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; Accessible.role: Accessible.Heading; Accessible.name: text }
            Text { Layout.fillWidth: true; text: root.backend.confirmationText || "Review this action before continuing."; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap }
            InlineMessage { Layout.fillWidth: true; severity: "warning"; title: "What changes"; message: root.backend.confirmationImpact || "System settings may change." }
            InlineMessage { Layout.fillWidth: true; severity: "information"; title: "Recovery"; message: root.backend.confirmationRollback || "Review the backup and rollback options before confirming." }
            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: DesignMetrics.space12
                TextButton { id: cancelButton; text: "Cancel"; type: TextButton.Text; activeFocusOnTab: true; Accessible.name: "Cancel"; onClicked: root.backend.cancelConfirmation() }
                TextButton { id: confirmButton; text: root.backend.pendingAction === "rollback" ? "Restore this backup" : "Confirm"; type: TextButton.Filled; activeFocusOnTab: true; Accessible.name: text; onClicked: root.backend.confirmAction() }
            }
        }
    }

    onVisibleChanged: {
        if (visible) {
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
