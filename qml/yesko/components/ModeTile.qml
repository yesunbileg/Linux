import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root
    property string modeId: ""
    property string label: "Mode"
    property string icon: "circle"
    property bool selected: false
    property bool loading: false
    property bool error: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property int tileWidth: 112
    property int tileHeight: 72
    signal selectedByUser(string modeId)

    width: tileWidth
    height: tileHeight
    activeFocusOnTab: enabled && visible
    scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : selected ? MotionTokens.scaleValue(1.04) : 1
    y: hover.hovered && enabled ? -MotionTokens.translation(MotionTokens.hoverLift) : 0

    Accessible.role: Accessible.RadioButton
    Accessible.name: label
    Accessible.checked: selected
    Accessible.focusable: enabled
    Accessible.onPressAction: root.activate()

    function activate(): void { if (enabled && !loading) selectedByUser(modeId); }

    Rectangle {
        anchors.fill: parent
        radius: DesignMetrics.radiusControl
        color: root.selected ? ThemeRoles.accentContainer : ThemeRoles.surfaceHigh
        border.width: root.activeFocus || root.selected ? 2 : 1
        border.color: root.error ? ThemeRoles.error : root.selected ? ThemeRoles.accent : ThemeRoles.outlineVariant
    }
    ColumnLayout {
        anchors.centerIn: parent
        spacing: DesignMetrics.space4
        MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: root.loading ? "progress_activity" : root.error ? "error" : root.icon; color: root.error ? ThemeRoles.error : root.selected ? ThemeRoles.onAccentContainer : ThemeRoles.textSecondary; fontStyle: Tokens.font.icon.medium; RotationAnimation on rotation { running: root.visible && root.loading && !root.reducedMotion; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
        Text { Layout.alignment: Qt.AlignHCenter; text: root.label; color: root.selected ? ThemeRoles.onAccentContainer : ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.labelText; font.weight: Font.DemiBold }
    }
    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled && !root.loading; onTapped: root.activate() }
    Keys.onPressed: event => { if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { root.activate(); event.accepted = true; } }
    Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
    Behavior on y { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
}
