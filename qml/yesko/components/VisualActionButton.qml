import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root

    property string text: "Action"
    property string icon: ""
    property string visualState: loading ? "loading" : success ? "success" : warning ? "warning" : error ? "error" : "idle"
    property string kind: "tonal" // primary, tonal, text, danger
    property bool loading: false
    property bool success: false
    property bool warning: false
    property bool error: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property int minimumButtonWidth: 120
    property int minimumButtonHeight: DesignMetrics.targetPreferred
    property string accessibleDescription: ""
    signal clicked

    activeFocusOnTab: enabled && visible
    implicitWidth: Math.max(minimumButtonWidth, content.implicitWidth + DesignMetrics.space32)
    implicitHeight: Math.max(minimumButtonHeight, content.implicitHeight + DesignMetrics.space16)
    opacity: enabled ? 1 : 0.48
    scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : 1
    y: hover.hovered && enabled ? -MotionTokens.translation(MotionTokens.hoverLift) : 0

    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.description: accessibleDescription
    Accessible.focusable: enabled
    Accessible.onPressAction: root.activate()

    function activate(): void {
        if (enabled && !loading)
            clicked();
    }

    readonly property color fillColour: kind === "primary" ? ThemeRoles.accent
                                             : kind === "danger" ? ThemeRoles.errorContainer
                                             : kind === "text" ? "transparent"
                                             : ThemeRoles.accentContainer
    readonly property color foregroundColour: kind === "primary" ? ThemeRoles.onAccent
                                                   : kind === "danger" ? ThemeRoles.onErrorContainer
                                                   : kind === "text" ? (error ? ThemeRoles.error : ThemeRoles.accent)
                                                   : ThemeRoles.onAccentContainer

    Rectangle {
        anchors.fill: parent
        radius: DesignMetrics.radiusControl
        color: root.fillColour
        border.width: root.activeFocus ? 2 : kind === "text" ? 0 : 1
        border.color: root.activeFocus ? ThemeRoles.accent
                                       : root.error ? ThemeRoles.error
                                                    : root.warning ? ThemeRoles.warning
                                                                   : ThemeRoles.cardBorder
        opacity: hover.hovered && root.enabled ? 1 : 0.92
    }

    RowLayout {
        id: content
        anchors.centerIn: parent
        spacing: DesignMetrics.space8

        MaterialIcon {
            id: stateIcon
            visible: root.icon.length > 0 || root.visualState !== "idle"
            text: root.visualState === "loading" ? "progress_activity"
                  : root.visualState === "success" ? "check"
                  : root.visualState === "warning" ? "warning"
                  : root.visualState === "error" ? "error"
                  : root.icon
            color: root.foregroundColour
            fontStyle: Tokens.font.icon.medium
            transformOrigin: Item.Center

            RotationAnimation on rotation {
                running: root.visible && root.loading && !root.reducedMotion
                from: 0
                to: 360
                duration: 900
                loops: Animation.Infinite
            }
        }

        Text {
            text: root.text
            color: root.foregroundColour
            font.pixelSize: DesignMetrics.bodyText
            font.weight: Font.DemiBold
            elide: Text.ElideRight
        }
    }

    HoverHandler { id: hover; enabled: root.enabled }
    TapHandler { id: tap; enabled: root.enabled && !root.loading; onTapped: root.activate() }

    Keys.onPressed: event => {
        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && root.enabled) {
            root.activate();
            event.accepted = true;
        }
    }

    Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
    Behavior on y { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
}
