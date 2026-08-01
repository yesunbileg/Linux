import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    property bool open: false
    property string purpose: "Authorization required"
    property string submitText: "Continue"
    property bool reducedMotion: MotionTokens.reducedMotion
    property var previousFocusItem: null
    property alias panelScale: panel.scale
    signal submitted(string password)
    signal cancelled

    anchors.fill: parent
    visible: opacity > 0
    opacity: open ? 1 : 0
    z: 105
    focus: open
    Keys.onEscapePressed: root.safeCancel()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: "Authorization required"

    function focusNext(backwards: bool): void {
        const controls = [passwordInput, cancelButton, submitButton].filter(item => item.enabled && item.visible);
        let index = controls.indexOf(root.Window.window?.activeFocusItem);
        if (index < 0) index = backwards ? 0 : -1;
        index = (index + (backwards ? -1 : 1) + controls.length) % controls.length;
        controls[index].forceActiveFocus();
    }
    function safeCancel(): void {
        passwordInput.text = "";
        cancelled();
    }
    function submit(): void {
        if (!passwordInput.text.length)
            return;
        const secret = passwordInput.text;
        passwordInput.text = "";
        submitted(secret);
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.48) }

    GlassPanel {
        id: panel
        anchors.centerIn: parent
        width: Math.min(520, Math.max(400, parent.width - DesignMetrics.space48 * 2))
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
            MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "shield_lock"; color: ThemeRoles.accent; fontStyle: Tokens.font.icon.large }
            Text { Layout.fillWidth: true; text: "Authorization required"; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText; font.weight: Font.DemiBold }
            Text { Layout.fillWidth: true; text: root.purpose + "\n\nThe password is sent to sudo over standard input and is not stored."; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }
            Rectangle { Layout.fillWidth: true; Layout.preferredHeight: 48; radius: DesignMetrics.radiusInput; color: ThemeRoles.surfaceLow; border.width: passwordInput.activeFocus ? 2 : 1; border.color: passwordInput.activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                TextInput { id: passwordInput; anchors.fill: parent; anchors.margins: DesignMetrics.space12; echoMode: TextInput.Password; color: ThemeRoles.textPrimary; selectionColor: ThemeRoles.accent; selectedTextColor: ThemeRoles.onAccent; font.pixelSize: DesignMetrics.bodyText; activeFocusOnTab: true; Accessible.role: Accessible.EditableText; Accessible.name: "Password"; Keys.onReturnPressed: root.submit(); Keys.onEnterPressed: root.submit() }
            }
            RowLayout { Layout.alignment: Qt.AlignRight; spacing: DesignMetrics.space12
                VisualActionButton { id: cancelButton; text: "Cancel"; kind: "text"; onClicked: root.safeCancel() }
                VisualActionButton { id: submitButton; text: root.submitText; kind: "primary"; enabled: passwordInput.text.length > 0; onClicked: root.submit() }
            }
        }
    }

    onOpenChanged: {
        passwordInput.text = "";
        if (open) {
            previousFocusItem = root.Window.window?.activeFocusItem ?? null;
            Qt.callLater(passwordInput.forceActiveFocus);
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
