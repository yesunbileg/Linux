pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property real capacity: -1
    property string chargingState: "unknown"
    property int startThreshold: -1
    property int endThreshold: -1
    property string mode: "unknown" // safe, auto, full, unknown
    property string pendingMode: ""
    property bool busy: false
    property bool error: false
    property bool pageActive: visible
    property bool reducedMotion: MotionTokens.reducedMotion
    signal modePreviewRequested(string modeId)

    readonly property real geometryScale: DesignMetrics.clamp(Math.min(width / 620, height / 540), 0.80, 1.18)
    readonly property real batteryWidth: DesignMetrics.clamp(260 * geometryScale, 210, 310)
    readonly property real batteryHeight: DesignMetrics.clamp(410 * geometryScale, 330, 490)
    readonly property real ringDiameter: DesignMetrics.clamp(460 * geometryScale, 370, 540)
    readonly property real ringStroke: DesignMetrics.clamp(18 * geometryScale, 14, 22)
    readonly property real targetSize: DesignMetrics.clamp(52 * geometryScale, 44, 56)
    readonly property real terminalWidth: DesignMetrics.clamp(74 * geometryScale, 64, 84)
    readonly property real terminalHeight: DesignMetrics.clamp(22 * geometryScale, 18, 26)
    readonly property real innerInsetX: 18 * batteryWidth / 260
    readonly property real innerTopInset: 24 * batteryHeight / 410
    readonly property real innerBottomInset: 20 * batteryHeight / 410
    readonly property real usableFillHeight: batteryHeight - innerTopInset - innerBottomInset
    readonly property real clampedCapacity: capacity < 0 ? 0 : Math.max(0, Math.min(100, capacity))
    readonly property real fillHeight: usableFillHeight * clampedCapacity / 100
    readonly property bool capacityKnown: capacity >= 0
    readonly property string normalizedChargingState: chargingState.toLowerCase()
    readonly property bool charging: normalizedChargingState.includes("charging")
                                     && !normalizedChargingState.includes("not charging")
                                     && !normalizedChargingState.includes("discharg")
    readonly property bool particlesRunning: pageActive && visible && charging && capacityKnown && !reducedMotion
    readonly property color energyColour: mode === "full" ? ThemeRoles.warning : mode === "safe" ? ThemeRoles.success : ThemeRoles.accent
    readonly property var modeOptions: [
        { id: "safe", label: "80", icon: "shield", angle: 210 },
        { id: "auto", label: "Auto", icon: "sync", angle: 270 },
        { id: "full", label: "100", icon: "battery_full", angle: 330 }
    ]

    function radians(degrees: real): real { return degrees * Math.PI / 180; }
    function requestRepaint(): void { ringCanvas.requestPaint(); }
    function focusMode(modeId: string): void {
        for (let index = 0; index < modeRepeater.count; ++index) {
            const item = modeRepeater.itemAt(index);
            if (item?.modelData?.id === modeId) {
                item.forceActiveFocus();
                return;
            }
        }
    }

    onModeChanged: requestRepaint()
    onPendingModeChanged: requestRepaint()
    onErrorChanged: requestRepaint()
    onRingDiameterChanged: requestRepaint()
    onRingStrokeChanged: requestRepaint()

    Canvas {
        id: ringCanvas
        anchors.centerIn: parent
        width: root.ringDiameter
        height: root.ringDiameter
        antialiasing: true

        function drawArc(ctx, startDegrees, endDegrees, colour, strokeWidth, alpha) {
            ctx.beginPath();
            ctx.lineWidth = strokeWidth;
            ctx.lineCap = "round";
            ctx.strokeStyle = colour;
            ctx.globalAlpha = alpha;
            ctx.arc(ringCanvas.width / 2, ringCanvas.height / 2, (Math.min(ringCanvas.width, ringCanvas.height) - root.ringStroke * 2.2) / 2,
                    root.radians(360 - startDegrees), root.radians(360 - endDegrees), true);
            ctx.stroke();
            ctx.globalAlpha = 1;
        }

        function drawGhost(ctx, centerDegrees, colour) {
            const segment = 4;
            for (let offset = -15; offset < 15; offset += 8)
                drawArc(ctx, centerDegrees + offset, centerDegrees + Math.min(offset + segment, 15), colour, root.ringStroke * 0.72, 0.72);
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            drawArc(ctx, 0, 359.9, ThemeRoles.outlineVariant, root.ringStroke, 0.30);
            if (root.mode === "safe") {
                drawArc(ctx, 190, 218, ThemeRoles.success, root.ringStroke, 0.96);
                drawArc(ctx, 218, 345, ThemeRoles.outlineVariant, root.ringStroke, 0.12);
            } else if (root.mode === "full") {
                drawArc(ctx, 190, 285, ThemeRoles.accent, root.ringStroke, 0.88);
                drawArc(ctx, 285, 345, ThemeRoles.warning, root.ringStroke, 0.94);
            } else if (root.mode === "auto") {
                drawArc(ctx, 190, 228, ThemeRoles.success, root.ringStroke, 0.90);
                drawArc(ctx, 252, 288, ThemeRoles.accent, root.ringStroke, 0.92);
                drawArc(ctx, 312, 345, ThemeRoles.warning, root.ringStroke, 0.90);
            }
            if (root.pendingMode.length) {
                const target = root.modeOptions.find(option => option.id === root.pendingMode);
                if (target)
                    drawGhost(ctx, target.angle, ThemeRoles.accent);
            }
            if (root.error)
                drawArc(ctx, 350, 385, ThemeRoles.error, root.ringStroke * 0.70, 0.90);
        }
    }

    Image {
        anchors.centerIn: ringCanvas
        width: root.ringDiameter
        height: root.ringDiameter
        source: "../assets/svg/power/power_ring_ticks.svg"
        fillMode: Image.PreserveAspectFit
        opacity: 0.75
        smooth: true
    }

    Item {
        id: battery
        width: root.batteryWidth
        height: root.batteryHeight
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.terminalHeight * 0.2

        Image {
            anchors.fill: parent
            source: "../assets/svg/power/power_battery_shadow.svg"
            fillMode: Image.Stretch
            smooth: true
        }
        Image {
            anchors.fill: parent
            source: "../assets/svg/power/power_battery_shell_back.svg"
            fillMode: Image.Stretch
            smooth: true
        }
        Image {
            anchors.fill: parent
            source: "../assets/svg/power/power_battery_inner_mask.svg"
            fillMode: Image.Stretch
            smooth: true
            opacity: 0.035
        }

        Item {
            id: fillViewport
            x: root.innerInsetX
            y: root.innerTopInset
            width: battery.width - root.innerInsetX * 2
            height: root.usableFillHeight
            clip: true

            Rectangle {
                id: chargeFill
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: root.fillHeight
                radius: Math.min(30, width * 0.14)
                visible: root.capacityKnown
                gradient: Gradient {
                    GradientStop { position: 0; color: ThemeRoles.withAlpha(root.energyColour, 0.74) }
                    GradientStop { position: 0.74; color: root.energyColour }
                    GradientStop { position: 1; color: ThemeRoles.withAlpha("#FFFFFF", 0.86) }
                }
                Behavior on height {
                    NumberAnimation {
                        duration: root.reducedMotion ? 100 : 260
                        easing.type: MotionTokens.easingStandard
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    height: root.charging ? 3 : 2
                    radius: height / 2
                    color: ThemeRoles.withAlpha("#FFFFFF", root.charging ? 0.92 : 0.42)
                }
            }

            Rectangle {
                anchors.fill: parent
                visible: !root.capacityKnown
                radius: Math.min(30, width * 0.14)
                color: ThemeRoles.withAlpha(ThemeRoles.outlineVariant, 0.20)
                opacity: 0.7
            }

            Repeater {
                model: 10
                delegate: Rectangle {
                    required property int index
                    width: 3 + index % 5
                    height: width
                    radius: width / 2
                    x: 12 + (index * 31) % Math.max(24, fillViewport.width - 24)
                    y: fillViewport.height + 12
                    color: ThemeRoles.withAlpha("#FFFFFF", 0.88)
                    opacity: 0
                    visible: root.particlesRunning

                    SequentialAnimation on y {
                        running: root.particlesRunning
                        loops: Animation.Infinite
                        PauseAnimation { duration: index * 110 }
                        NumberAnimation {
                            from: fillViewport.height + 12
                            to: -12
                            duration: 1000 + index * 36
                            easing.type: Easing.Linear
                        }
                    }
                    SequentialAnimation on opacity {
                        running: root.particlesRunning
                        loops: Animation.Infinite
                        PauseAnimation { duration: index * 110 }
                        NumberAnimation { from: 0; to: 0.8; duration: 180 }
                        PauseAnimation { duration: 540 + index * 24 }
                        NumberAnimation { from: 0.8; to: 0; duration: 260 }
                    }
                }
            }
        }

        Image {
            anchors.fill: parent
            source: "../assets/svg/power/power_battery_shell_front.svg"
            fillMode: Image.Stretch
            smooth: true
        }
        Image {
            anchors.fill: parent
            source: "../assets/svg/power/power_battery_glass_highlight.svg"
            fillMode: Image.Stretch
            smooth: true
            opacity: ThemeRoles.darkTheme ? 0.86 : 0.58
        }

        Image {
            width: root.terminalWidth
            height: root.terminalHeight
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.top
            anchors.bottomMargin: -13 * root.geometryScale
            source: "../assets/svg/power/power_battery_terminal.svg"
            fillMode: Image.Stretch
            smooth: true
        }

        Image {
            width: DesignMetrics.clamp(48 * root.geometryScale, 42, 58)
            height: width * 4 / 3
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: 54 * root.geometryScale
            source: "../assets/svg/power/power_battery_lightning.svg"
            visible: root.charging
            opacity: root.reducedMotion ? 0.82 : 1
            fillMode: Image.PreserveAspectFit

            SequentialAnimation on opacity {
                running: root.charging && root.pageActive && !root.reducedMotion
                loops: Animation.Infinite
                NumberAnimation { from: 0.55; to: 1; duration: 700 }
                NumberAnimation { from: 1; to: 0.55; duration: 700 }
            }
        }

        Rectangle {
            width: DesignMetrics.clamp(56 * root.geometryScale, 46, 64)
            height: width
            radius: width / 2
            x: parent.width - width + 24 * root.geometryScale
            y: parent.height * 0.68
            visible: root.mode === "safe"
            color: ThemeRoles.success
            border.width: 1
            border.color: ThemeRoles.withAlpha(ThemeRoles.onAccent, 0.34)
            Image {
                anchors.centerIn: parent
                width: parent.width * 0.78
                height: width
                source: "../assets/svg/power/power_battery_shield.svg"
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }

        ColumnLayout {
            anchors.centerIn: parent
            spacing: DesignMetrics.space2
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.capacityKnown ? Math.round(root.capacity) + "%" : "—%"
                color: ThemeRoles.textPrimary
                font.pixelSize: DesignMetrics.responsiveValue(40, 48, 56, root.width, root.height)
                font.weight: Font.Bold
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: root.chargingState.length ? root.chargingState : "Unknown"
                color: ThemeRoles.textSecondary
                font.pixelSize: DesignMetrics.secondaryText
                elide: Text.ElideRight
            }
        }
    }

    Image {
        id: autoForward
        width: 72 * root.geometryScale
        height: 28 * root.geometryScale
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.max(24, (parent.height - root.ringDiameter) / 2 + 18)
        source: "../assets/svg/power/power_ring_arrow_forward.svg"
        visible: root.mode === "auto"
        opacity: root.reducedMotion ? 0.70 : 0.32
        SequentialAnimation on opacity {
            running: root.mode === "auto" && root.pageActive && !root.reducedMotion && !root.busy
            loops: Animation.Infinite
            NumberAnimation { from: 0.28; to: 1; duration: 1400 }
            PauseAnimation { duration: 500 }
            NumberAnimation { from: 1; to: 0.28; duration: 260 }
            PauseAnimation { duration: 2200 }
        }
    }
    Image {
        id: autoReturn
        width: 72 * root.geometryScale
        height: 28 * root.geometryScale
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: autoForward.top
        anchors.bottomMargin: DesignMetrics.space4
        source: "../assets/svg/power/power_ring_arrow_return.svg"
        visible: root.mode === "auto"
        opacity: root.reducedMotion ? 0.70 : 0.28
        SequentialAnimation on opacity {
            running: root.mode === "auto" && root.pageActive && !root.reducedMotion && !root.busy
            loops: Animation.Infinite
            PauseAnimation { duration: 1900 }
            NumberAnimation { from: 0.28; to: 1; duration: 1400 }
            PauseAnimation { duration: 800 }
            NumberAnimation { from: 1; to: 0.28; duration: 260 }
        }
    }

    Repeater {
        id: modeRepeater
        model: root.modeOptions
        delegate: Item {
            id: target
            required property var modelData
            required property int index
            readonly property real angleRadians: root.radians(modelData.angle)
            readonly property bool selected: root.mode === modelData.id
            readonly property bool pending: root.pendingMode === modelData.id
            readonly property real selectedScale: selected ? 1.04 : 1
            readonly property real radialLift: hover.hovered && enabled ? 2 : 0
            readonly property real orbitRadius: (root.ringDiameter - root.ringStroke * 2.2) / 2 + radialLift
            width: root.targetSize
            height: root.targetSize
            x: root.width / 2 + Math.cos(angleRadians) * orbitRadius - width / 2
            y: root.height / 2 - Math.sin(angleRadians) * orbitRadius - height / 2
            scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : MotionTokens.scaleValue(selectedScale)
            activeFocusOnTab: enabled && visible
            enabled: !root.busy && !root.error

            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.id === "safe" ? "Safe 80 percent" : modelData.id === "auto" ? "Automatic 100 to 80 percent" : "Full 100 percent"
            Accessible.checked: selected
            Accessible.focusable: enabled
            Accessible.description: pending ? "Preview pending confirmation" : selected ? "Current battery mode" : "Select battery mode"
            Accessible.onPressAction: activate()

            function activate(): void {
                if (enabled)
                    root.modePreviewRequested(modelData.id);
            }

            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: target.selected ? ThemeRoles.accentContainer : ThemeRoles.surfaceHigh
                border.width: target.activeFocus || target.selected || target.pending ? 2 : 1
                border.color: target.pending ? ThemeRoles.accent : target.selected ? ThemeRoles.accent : ThemeRoles.outlineVariant
                opacity: target.pending ? 0.86 : 1
            }
            MaterialIcon {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: -7
                text: target.pending ? "progress_activity" : target.modelData.icon
                color: target.pending || target.selected ? ThemeRoles.accent : ThemeRoles.textSecondary
                fontStyle: Tokens.font.icon.large
                RotationAnimation on rotation {
                    running: target.pending && root.busy && !root.reducedMotion
                    from: 0
                    to: 360
                    duration: 900
                    loops: Animation.Infinite
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 4
                text: target.modelData.label
                color: target.selected || target.pending ? ThemeRoles.onAccentContainer : ThemeRoles.textPrimary
                font.pixelSize: target.modelData.id === "auto" ? DesignMetrics.technicalText : DesignMetrics.labelText
                font.weight: Font.DemiBold
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: parent.bottom
                anchors.topMargin: DesignMetrics.space4
                visible: target.pending
                text: "Preview"
                color: ThemeRoles.accent
                font.pixelSize: DesignMetrics.technicalText
            }
            HoverHandler { id: hover; enabled: target.enabled }
            TapHandler { id: tap; enabled: target.enabled; onTapped: target.activate() }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    target.activate();
                    event.accepted = true;
                }
            }
            Behavior on x { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
            Behavior on y { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
            Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
        }
    }

    StatusBadge {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        anchors.topMargin: Math.max(8, (parent.height - root.ringDiameter) / 2 - 18)
        visible: root.error
        status: "error"
        text: "Battery status error"
    }
}
