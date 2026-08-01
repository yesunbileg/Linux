pragma ComponentBehavior: Bound

import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property var managed: null
    property var healthy: null
    property string provider: ""
    property bool backendError: false
    property bool busy: false
    property bool pageActive: visible
    property bool reducedMotion: MotionTokens.reducedMotion
    signal shieldActivated

    readonly property real geometryScale: DesignMetrics.clamp(Math.min(width / 620, height / 360), 0.82, 1.16)
    readonly property real globeSize: 96 * geometryScale
    readonly property real shieldWidth: 160 * geometryScale
    readonly property real shieldHeight: 190 * geometryScale
    readonly property real computerWidth: 108 * geometryScale
    readonly property real computerHeight: 96 * geometryScale
    readonly property real flowY: height * 0.52
    readonly property real globeCenterX: width * 0.15
    readonly property real shieldCenterX: width * 0.50
    readonly property real computerCenterX: width * 0.85
    readonly property bool known: managed !== null && managed !== undefined
    readonly property bool managedHealthy: managed === true && healthy === true
    readonly property bool managedFailed: managed === true && healthy === false
    readonly property bool standardDns: managed === false
    readonly property bool packetsRunning: pageActive && visible && !reducedMotion && !busy && !backendError && known
    readonly property real packetEndX: managedFailed ? shieldCenterX - shieldWidth * 0.40 : computerCenterX - computerWidth * 0.48
    readonly property string stateLabel: backendError ? "DNS unavailable"
                                                 : !known ? "Checking"
                                                 : managedHealthy ? "Protected"
                                                 : managedFailed ? "DNS needs attention"
                                                 : managed === true ? "Managed DNS"
                                                 : "Standard DNS"
    function focusShield(): void { shield.forceActiveFocus(); }

    readonly property color stateColour: backendError ? ThemeRoles.error
                                                 : managedFailed ? ThemeRoles.warning
                                                 : managedHealthy ? ThemeRoles.success
                                                 : known ? ThemeRoles.accent
                                                 : ThemeRoles.textSecondary

    Rectangle {
        id: leftFlow
        x: root.globeCenterX + root.globeSize * 0.42
        y: root.flowY - height / 2
        width: Math.max(0, root.shieldCenterX - root.shieldWidth * 0.45 - x)
        height: 4
        radius: 2
        color: root.backendError ? ThemeRoles.error : root.managedFailed ? ThemeRoles.warning : ThemeRoles.accent
        opacity: root.backendError ? 0.48 : 0.62
    }
    Rectangle {
        id: rightFlow
        x: root.shieldCenterX + root.shieldWidth * 0.45
        y: root.flowY - height / 2
        width: Math.max(0, root.computerCenterX - root.computerWidth * 0.48 - x)
        height: 4
        radius: 2
        color: root.managedHealthy ? ThemeRoles.success : root.standardDns ? ThemeRoles.accent : ThemeRoles.outlineVariant
        opacity: root.backendError || root.managedFailed ? 0.12 : 0.58
    }
    Rectangle {
        x: root.shieldCenterX + root.shieldWidth * 0.45 + rightFlow.width * 0.40
        y: root.flowY - 5
        width: root.backendError || root.managedFailed ? 24 : 0
        height: 10
        color: ThemeRoles.surfaceHigh
        visible: width > 0
    }

    Repeater {
        model: 4
        delegate: Rectangle {
            required property int index
            width: 7 + index % 3
            height: width
            radius: width / 2
            x: root.globeCenterX + root.globeSize * 0.42
            y: root.flowY - height / 2 + (index % 2 ? 6 : -6)
            color: root.managedFailed ? ThemeRoles.warning : root.managedHealthy ? ThemeRoles.success : ThemeRoles.accent
            opacity: 0
            visible: root.packetsRunning

            SequentialAnimation on x {
                running: root.packetsRunning
                loops: Animation.Infinite
                PauseAnimation { duration: index * 280 }
                NumberAnimation {
                    from: root.globeCenterX + root.globeSize * 0.42
                    to: root.packetEndX
                    duration: 1300 + index * 90
                    easing.type: Easing.Linear
                }
            }
            SequentialAnimation on opacity {
                running: root.packetsRunning
                loops: Animation.Infinite
                PauseAnimation { duration: index * 280 }
                NumberAnimation { from: 0; to: 0.86; duration: 180 }
                PauseAnimation { duration: 820 + index * 90 }
                NumberAnimation { from: 0.86; to: 0; duration: 280 }
            }
        }
    }

    Item {
        width: root.globeSize
        height: width
        x: root.globeCenterX - width / 2
        y: root.flowY - height / 2
        Image { anchors.fill: parent; source: "../assets/svg/network/network_globe_back.svg"; fillMode: Image.Stretch; smooth: true }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_globe_grid.svg"; fillMode: Image.Stretch; smooth: true; opacity: 0.86 }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_globe_glass.svg"; fillMode: Image.Stretch; smooth: true }
    }

    Item {
        id: shield
        width: root.shieldWidth
        height: root.shieldHeight
        x: root.shieldCenterX - width / 2
        y: root.flowY - height / 2
        activeFocusOnTab: enabled && visible
        enabled: !root.busy
        scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : hover.hovered ? MotionTokens.scaleValue(1.02) : 1

        Accessible.role: Accessible.Button
        Accessible.name: "DNS shield"
        Accessible.description: root.stateLabel + (root.provider.length ? ". Resolver " + root.provider : "")
        Accessible.focusable: enabled
        Accessible.onPressAction: activate()

        function activate(): void { if (enabled) root.shieldActivated(); }

        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.94
            height: width
            radius: width / 2
            color: ThemeRoles.withAlpha(root.stateColour, root.managedHealthy ? 0.16 : root.managedFailed || root.backendError ? 0.14 : 0.10)
        }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_shield_back.svg"; fillMode: Image.Stretch; smooth: true; opacity: root.standardDns ? 0.56 : 1 }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_shield_inner.svg"; fillMode: Image.Stretch; smooth: true; opacity: root.standardDns ? 0.28 : 0.84 }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_shield_front.svg"; fillMode: Image.Stretch; smooth: true; opacity: root.standardDns ? 0.54 : 1 }
        Rectangle {
            width: 54 * root.geometryScale
            height: width
            radius: width / 2
            anchors.centerIn: parent
            visible: root.managedHealthy || root.managedFailed || root.backendError
            color: root.stateColour
            border.width: 1
            border.color: ThemeRoles.withAlpha(ThemeRoles.onAccent, 0.32)
            Image {
                anchors.centerIn: parent
                width: parent.width * 0.68
                height: width
                source: root.managedFailed || root.backendError
                    ? "../assets/svg/network/network_shield_warning.svg"
                    : "../assets/svg/network/network_shield_check.svg"
                fillMode: Image.PreserveAspectFit
                smooth: true
            }
        }
        MaterialIcon {
            anchors.centerIn: parent
            text: "public"
            visible: root.standardDns
            color: ThemeRoles.textSecondary
            fontStyle: Tokens.font.icon.extraLarge
        }
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.72
            height: width
            radius: width / 2
            color: "transparent"
            border.width: 3
            border.color: ThemeRoles.accent
            visible: !root.known && !root.backendError
            RotationAnimation on rotation {
                running: visible && root.pageActive && !root.reducedMotion
                from: 0
                to: 360
                duration: 1100
                loops: Animation.Infinite
            }
        }
        Rectangle {
            anchors.fill: parent
            anchors.margins: -4
            radius: DesignMetrics.radiusMainPanel
            color: "transparent"
            border.width: 2
            border.color: ThemeRoles.accent
            visible: shield.activeFocus
        }
        HoverHandler { id: hover; enabled: shield.enabled }
        TapHandler { id: tap; enabled: shield.enabled; onTapped: shield.activate() }
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                shield.activate();
                event.accepted = true;
            }
        }
        Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
    }

    Item {
        width: root.computerWidth
        height: root.computerHeight
        x: root.computerCenterX - width / 2
        y: root.flowY - height / 2
        Image { anchors.fill: parent; source: "../assets/svg/network/network_computer_back.svg"; fillMode: Image.Stretch; smooth: true }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_computer_screen.svg"; fillMode: Image.Stretch; smooth: true; opacity: root.backendError || root.managedFailed ? 0.34 : 1 }
        Image { anchors.fill: parent; source: "../assets/svg/network/network_computer_glass.svg"; fillMode: Image.Stretch; smooth: true }
    }

    Column {
        anchors.horizontalCenter: shield.horizontalCenter
        anchors.top: shield.bottom
        anchors.topMargin: DesignMetrics.space8
        spacing: DesignMetrics.space2
        Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.stateLabel; color: root.stateColour; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
        Text { anchors.horizontalCenter: parent.horizontalCenter; visible: root.provider.length > 0; text: root.provider; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText; elide: Text.ElideRight; width: 180; horizontalAlignment: Text.AlignHCenter }
    }
}
