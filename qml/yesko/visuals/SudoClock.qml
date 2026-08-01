pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property int policyMinutes: -1
    property bool policyDefault: false
    property var cacheActive: null
    property int remainingMinutes: -1
    property bool remainingReliable: false
    property string pendingPolicy: ""
    property bool busy: false
    property bool error: false
    property bool reducedMotion: MotionTokens.reducedMotion
    signal policyRequested(string policyId)
    signal lockRequested

    readonly property real clockDiameter: DesignMetrics.clamp(Math.min(width, height - 68), 230, 320)
    readonly property real geometryScale: clockDiameter / 280
    readonly property string selectedPolicy: policyDefault ? "default"
                                                  : policyMinutes === 5 ? "5"
                                                  : policyMinutes === 15 ? "15"
                                                  : policyMinutes === 30 ? "30"
                                                  : "unknown"
    readonly property var options: [
        { id: "5", label: "5 min", angle: 180 },
        { id: "15", label: "15 min", angle: 270 },
        { id: "30", label: "30 min", angle: 0 },
        { id: "default", label: "Default", angle: 90 }
    ]
    readonly property bool remainingKnown: remainingReliable && remainingMinutes >= 0 && policyMinutes > 0
    readonly property real remainingRatio: remainingKnown ? Math.max(0, Math.min(1, remainingMinutes / policyMinutes)) : 0

    function radians(value: real): real { return value * Math.PI / 180; }
    function focusPolicy(policyId: string): void {
        for (let index = 0; index < optionRepeater.count; ++index) {
            const item = optionRepeater.itemAt(index);
            if (item?.modelData?.id === policyId) {
                item.forceActiveFocus();
                return;
            }
        }
    }

    Canvas {
        id: ring
        width: root.clockDiameter
        height: root.clockDiameter
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        antialiasing: true

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            const radius = width / 2 - 16 * root.geometryScale;
            ctx.lineCap = "round";
            ctx.lineWidth = 12 * root.geometryScale;
            ctx.strokeStyle = ThemeRoles.outlineVariant;
            ctx.globalAlpha = 0.30;
            ctx.beginPath();
            ctx.arc(width / 2, height / 2, radius, 0, Math.PI * 2);
            ctx.stroke();
            if (root.remainingKnown) {
                ctx.globalAlpha = 0.92;
                ctx.strokeStyle = ThemeRoles.accent;
                ctx.beginPath();
                ctx.arc(width / 2, height / 2, radius, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * root.remainingRatio);
                ctx.stroke();
            }
            ctx.globalAlpha = 1;
        }
    }

    onRemainingRatioChanged: ring.requestPaint()
    onClockDiameterChanged: ring.requestPaint()

    Image {
        anchors.fill: ring
        source: "../assets/svg/network/network_clock_ticks.svg"
        fillMode: Image.Stretch
        smooth: true
    }

    Image {
        width: 24 * root.geometryScale
        height: 116 * root.geometryScale
        x: ring.x + ring.width / 2 - width / 2
        y: ring.y + ring.height / 2 - height + 10 * root.geometryScale
        source: "../assets/svg/network/network_clock_hand.svg"
        fillMode: Image.Stretch
        transformOrigin: Item.Bottom
        rotation: root.remainingKnown ? 360 * (1 - root.remainingRatio) : 0
        visible: root.remainingKnown
        Behavior on rotation { NumberAnimation { duration: root.reducedMotion ? 100 : 180; easing.type: MotionTokens.easingStandard } }
    }

    Item {
        id: lockVisual
        width: 84 * root.geometryScale
        height: 96 * root.geometryScale
        anchors.centerIn: ring

        Image {
            width: parent.width
            height: parent.height
            source: "../assets/svg/network/network_lock_shackle.svg"
            fillMode: Image.Stretch
            transformOrigin: Item.Bottom
            rotation: root.cacheActive === true ? -18 : 0
            x: root.cacheActive === true ? 8 * root.geometryScale : 0
            Behavior on rotation { NumberAnimation { duration: root.reducedMotion ? 100 : 180; easing.type: MotionTokens.easingStandard } }
            Behavior on x { NumberAnimation { duration: root.reducedMotion ? 100 : 180; easing.type: MotionTokens.easingStandard } }
        }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_lock_body.svg"; fillMode: Image.Stretch; smooth: true }
        MaterialIcon {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 18 * root.geometryScale
            text: root.busy ? "progress_activity" : root.error ? "error" : root.cacheActive === true ? "lock_open" : "lock"
            color: root.error ? ThemeRoles.error : root.cacheActive === true ? ThemeRoles.accent : ThemeRoles.textPrimary
            fontStyle: Tokens.font.icon.large
            RotationAnimation on rotation { running: root.busy && !root.reducedMotion; from: 0; to: 360; duration: 900; loops: Animation.Infinite }
        }
    }

    ColumnLayout {
        anchors.horizontalCenter: ring.horizontalCenter
        anchors.top: lockVisual.bottom
        anchors.topMargin: DesignMetrics.space8
        spacing: DesignMetrics.space2
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.cacheActive === true ? "Sudo access active" : root.cacheActive === false ? "Sudo locked" : "Cache state unknown"
            color: root.error ? ThemeRoles.error : ThemeRoles.textPrimary
            font.pixelSize: DesignMetrics.sectionTitleText
            font.weight: Font.DemiBold
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            visible: root.remainingKnown
            text: root.remainingMinutes + " min remaining"
            color: ThemeRoles.textSecondary
            font.pixelSize: DesignMetrics.labelText
        }
    }

    Repeater {
        id: optionRepeater
        model: root.options
        delegate: Item {
            id: target
            required property var modelData
            required property int index
            readonly property real angle: root.radians(modelData.angle)
            readonly property real orbitRadius: root.clockDiameter / 2 - 26 * root.geometryScale + (hover.hovered && enabled ? 2 : 0)
            readonly property bool selected: root.selectedPolicy === modelData.id
            readonly property bool pending: root.pendingPolicy === modelData.id
            width: Math.max(48, 58 * root.geometryScale)
            height: Math.max(44, 50 * root.geometryScale)
            x: ring.x + ring.width / 2 + Math.cos(angle) * orbitRadius - width / 2
            y: ring.y + ring.height / 2 + Math.sin(angle) * orbitRadius - height / 2
            activeFocusOnTab: enabled && visible
            enabled: !root.busy
            scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : selected ? MotionTokens.scaleValue(1.04) : 1

            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.label + " sudo timeout"
            Accessible.checked: selected
            Accessible.description: pending ? "Pending confirmation" : selected ? "Current configured policy" : "Choose sudo policy"
            Accessible.focusable: enabled
            Accessible.onPressAction: activate()

            function activate(): void { if (enabled && !selected) root.policyRequested(modelData.id); }

            Rectangle {
                anchors.fill: parent
                radius: DesignMetrics.pillRadius(height)
                color: target.selected ? ThemeRoles.accentContainer : ThemeRoles.surfaceHigh
                border.width: target.activeFocus || target.selected || target.pending ? 2 : 1
                border.color: target.pending || target.selected ? ThemeRoles.accent : ThemeRoles.outlineVariant
            }
            RowLayout {
                anchors.centerIn: parent
                spacing: DesignMetrics.space4
                MaterialIcon { visible: target.pending; text: "progress_activity"; color: ThemeRoles.accent; fontStyle: Tokens.font.icon.medium; RotationAnimation on rotation { running: target.pending && root.busy && !root.reducedMotion; from: 0; to: 360; duration: 900; loops: Animation.Infinite } }
                Text { text: target.modelData.label; color: target.selected ? ThemeRoles.onAccentContainer : ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.labelText; font.weight: Font.DemiBold }
            }
            HoverHandler { id: hover; enabled: target.enabled }
            TapHandler { id: tap; enabled: target.enabled; onTapped: target.activate() }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    target.activate(); event.accepted = true;
                }
            }
            Behavior on x { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
            Behavior on y { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
            Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
        }
    }

    VisualActionButton {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        text: root.busy ? "Working…" : "Lock now"
        icon: "lock"
        kind: "tonal"
        loading: root.busy
        enabled: !root.busy
        accessibleDescription: "Invalidate the current administrator authentication cache"
        onClicked: root.lockRequested()
    }
}
