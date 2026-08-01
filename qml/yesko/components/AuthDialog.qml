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
    anchors.fill: parent
    z: 100
    visible: opacity > 0
    opacity: backend.authVisible ? 1 : 0
    focus: backend.authVisible
    Keys.onEscapePressed: root.close()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: "Authorization required"
    Accessible.description: backend.authPurpose

    function close(): void {
        password.text = "";
        backend.cancelAuth();
    }

    function focusNext(backwards: bool): void {
        const controls = [password, cancelButton, submitButton].filter(item => item.enabled && item.visible);
        if (!controls.length)
            return;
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
        width: Math.min(520, Math.max(400, parent.width - DesignMetrics.space48 * 2))
        implicitHeight: content.implicitHeight + DesignMetrics.space48
        height: implicitHeight
        depthLevel: 3
        contentPadding: DesignMetrics.space24
        scale: root.backend.authVisible ? 1 : MotionTokens.scaleValue(MotionTokens.dialogStartScale)
        TapHandler { onTapped: eventPoint => eventPoint.accepted = true }

        ColumnLayout {
            id: content
            anchors.fill: parent
            spacing: DesignMetrics.space16

            MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "shield_lock"; color: ThemeRoles.accent; fontStyle: Tokens.font.icon.large }
            Text { Layout.fillWidth: true; text: "Authorization required"; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText; font.weight: Font.DemiBold; Accessible.role: Accessible.Heading; Accessible.name: text }
            Text { Layout.fillWidth: true; text: root.backend.authPurpose + "\n\nYour password is sent only to sudo over standard input and is never stored."; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                radius: DesignMetrics.radiusInput
                color: ThemeRoles.surfaceLow
                border.width: password.activeFocus ? 2 : 1
                border.color: password.activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                TextInput {
                    id: password
                    anchors.fill: parent
                    anchors.margins: DesignMetrics.space12
                    echoMode: TextInput.Password
                    inputMethodHints: Qt.ImhHiddenText | Qt.ImhNoPredictiveText
                    color: ThemeRoles.textPrimary
                    selectionColor: ThemeRoles.accent
                    selectedTextColor: ThemeRoles.onAccent
                    font.pixelSize: DesignMetrics.bodyText
                    activeFocusOnTab: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Password"
                    Keys.onReturnPressed: root.submit()
                    Keys.onEnterPressed: root.submit()
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignRight
                spacing: DesignMetrics.space12
                VisualActionButton { id: cancelButton; text: "Cancel"; kind: "text"; onClicked: root.close() }
                VisualActionButton { id: submitButton; text: "Continue"; kind: "primary"; enabled: password.text.length > 0; onClicked: root.submit() }
            }
        }
    }

    function submit(): void {
        if (!password.text.length)
            return;
        const secret = password.text;
        password.text = "";
        root.backend.submitPassword(secret);
    }

    onVisibleChanged: {
        if (visible) {
            previousFocusItem = root.Window.window?.activeFocusItem ?? null;
            password.text = "";
            Qt.callLater(password.forceActiveFocus);
        } else {
            password.text = "";
            const target = previousFocusItem;
            previousFocusItem = null;
            if (target && typeof target.forceActiveFocus === "function")
                Qt.callLater(target.forceActiveFocus);
        }
    }

    Behavior on opacity { NumberAnimation { duration: MotionTokens.duration(MotionTokens.dialogMinimum); easing.type: MotionTokens.easingStandard } }
    Behavior on panelScale { NumberAnimation { duration: MotionTokens.duration(MotionTokens.dialogMaximum); easing.type: MotionTokens.easingStandard } }
}
