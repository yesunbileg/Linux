import QtQuick
import Caelestia.Config
import QtQuick.Layouts
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property bool gesturesEnabled: true
    property string pointerPreset: "balanced"
    property string scrollPreset: "balanced"
    property bool reducedMotion: MotionTokens.reducedMotion
    property bool pageActive: visible
    signal pointerPresetSelected(string preset)
    signal scrollPresetSelected(string preset)

    implicitWidth: 320
    implicitHeight: 330

    readonly property real pointerDistance: pointerPreset === "precise" ? 54 : pointerPreset === "fast" ? 148 : 100
    readonly property real scrollDistance: scrollPreset === "precise" ? 34 : scrollPreset === "fast" ? 92 : 58

    ColumnLayout {
        anchors.fill: parent
        spacing: DesignMetrics.space12

        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 260
            Layout.preferredHeight: 160
            Image { anchors.fill: parent; source: Qt.resolvedUrl("../assets/svg/input/input_touchpad_frame.svg"); fillMode: Image.PreserveAspectFit; smooth: true }
            Item {
                id: cursorPreview
                anchors.centerIn: parent
                width: 260
                height: 110
                Rectangle {
                    id: finger
                    width: 30; height: 30; radius: 15
                    x: 34; y: 40
                    color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.72)
                    border.width: 2; border.color: ThemeRoles.accent
                    SequentialAnimation on x {
                        running: root.pageActive && root.gesturesEnabled && !root.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 134; duration: 900; easing.type: MotionTokens.easingStandard }
                        PauseAnimation { duration: 700 }
                        PropertyAction { value: 34 }
                    }
                }
                Rectangle {
                    anchors.left: finger.horizontalCenter
                    anchors.verticalCenter: finger.verticalCenter
                    width: Math.max(2, root.pointerDistance)
                    height: 3
                    radius: 2
                    color: ThemeRoles.withAlpha(ThemeRoles.accent, 0.42)
                }
                MaterialIcon { anchors.right: parent.right; anchors.rightMargin: 30; y: 38; text: "north_west"; color: ThemeRoles.textPrimary; fontStyle: Tokens.font.icon.large }
                Rectangle { visible: root.reducedMotion; x: 34; y: 88; width: 8; height: 8; radius: 4; color: ThemeRoles.accent }
                Rectangle { visible: root.reducedMotion; x: 34 + root.pointerDistance; y: 88; width: 8; height: 8; radius: 4; color: ThemeRoles.accent }
            }
        }

        Text { Layout.fillWidth: true; text: "Pointer feel"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: DesignMetrics.space8
            Repeater {
                model: [
                    { id: "precise", label: "Precise", icon: "center_focus_strong" },
                    { id: "balanced", label: "Balanced", icon: "balance" },
                    { id: "fast", label: "Fast", icon: "speed" }
                ]
                delegate: ModeTile {
                    required property var modelData
                    modeId: modelData.id
                    label: modelData.label
                    icon: modelData.icon
                    tileWidth: 90
                    tileHeight: 64
                    selected: root.pointerPreset === modelData.id
                    enabled: root.gesturesEnabled
                    onSelectedByUser: preset => root.pointerPresetSelected(preset)
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 72
            Rectangle { anchors.fill: parent; radius: DesignMetrics.radiusSmall; color: ThemeRoles.surface; border.width: 1; border.color: ThemeRoles.outlineVariant }
            Repeater {
                model: 5
                Rectangle { required property int index; x: 20; y: 14 + index * 10 - scrollMarker.y; width: parent.width - 40; height: 3; radius: 2; color: ThemeRoles.withAlpha(ThemeRoles.textSecondary, 0.28) }
            }
            Rectangle {
                id: scrollMarker
                width: 6; height: 24; radius: 3
                anchors.right: parent.right; anchors.rightMargin: 10
                y: 10
                color: ThemeRoles.accent
                SequentialAnimation on y {
                    running: root.pageActive && root.gesturesEnabled && !root.reducedMotion
                    loops: Animation.Infinite
                    NumberAnimation { to: Math.min(38, 10 + root.scrollDistance / 3); duration: 1000; easing.type: MotionTokens.easingStandard }
                    PropertyAction { value: 10 }
                }
            }
        }

        Text { Layout.fillWidth: true; text: "Scroll feel"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold }
        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: DesignMetrics.space8
            Repeater {
                model: [
                    { id: "precise", label: "Precise", icon: "south" },
                    { id: "balanced", label: "Balanced", icon: "swap_vert" },
                    { id: "fast", label: "Fast", icon: "keyboard_double_arrow_down" }
                ]
                delegate: ModeTile {
                    required property var modelData
                    modeId: modelData.id
                    label: modelData.label
                    icon: modelData.icon
                    tileWidth: 90
                    tileHeight: 64
                    selected: root.scrollPreset === modelData.id
                    enabled: root.gesturesEnabled
                    onSelectedByUser: preset => root.scrollPresetSelected(preset)
                }
            }
        }
    }
}
