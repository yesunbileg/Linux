pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.yesko.components

Item {
    id: root
    width: DesignMetrics.baseWidth
    height: DesignMetrics.baseHeight

    property bool lightBackground: false
    property bool reducedMotion: MotionTokens.reducedMotion
    property real previewScale: 1.0
    property string sizeMode: "preferred"
    readonly property url templateSource: Qt.resolvedUrl("../assets/svg/optimized/layer_template.svg")
    readonly property list<var> productionAssets: [
        { group: "input", label: "input_keyboard_deck_back", source: "../assets/svg/input/input_keyboard_deck_back.svg" },
        { group: "input", label: "input_keyboard_deck_highlight", source: "../assets/svg/input/input_keyboard_deck_highlight.svg" },
        { group: "input", label: "input_keyboard_deck_surface", source: "../assets/svg/input/input_keyboard_deck_surface.svg" },
        { group: "input", label: "input_touchpad_frame", source: "../assets/svg/input/input_touchpad_frame.svg" },
        { group: "power", label: "power_battery_glass_highlight", source: "../assets/svg/power/power_battery_glass_highlight.svg" },
        { group: "power", label: "power_battery_inner_mask", source: "../assets/svg/power/power_battery_inner_mask.svg" },
        { group: "power", label: "power_battery_lightning", source: "../assets/svg/power/power_battery_lightning.svg" },
        { group: "power", label: "power_battery_shadow", source: "../assets/svg/power/power_battery_shadow.svg" },
        { group: "power", label: "power_battery_shell_back", source: "../assets/svg/power/power_battery_shell_back.svg" },
        { group: "power", label: "power_battery_shell_front", source: "../assets/svg/power/power_battery_shell_front.svg" },
        { group: "power", label: "power_battery_shield", source: "../assets/svg/power/power_battery_shield.svg" },
        { group: "power", label: "power_battery_terminal", source: "../assets/svg/power/power_battery_terminal.svg" },
        { group: "power", label: "power_ring_arrow_forward", source: "../assets/svg/power/power_ring_arrow_forward.svg" },
        { group: "power", label: "power_ring_arrow_return", source: "../assets/svg/power/power_ring_arrow_return.svg" },
        { group: "power", label: "power_ring_ticks", source: "../assets/svg/power/power_ring_ticks.svg" },
        { group: "network", label: "network_clock_hand", source: "../assets/svg/network/network_clock_hand.svg" },
        { group: "network", label: "network_clock_ticks", source: "../assets/svg/network/network_clock_ticks.svg" },
        { group: "network", label: "network_computer_back", source: "../assets/svg/network/network_computer_back.svg" },
        { group: "network", label: "network_computer_glass", source: "../assets/svg/network/network_computer_glass.svg" },
        { group: "network", label: "network_computer_screen", source: "../assets/svg/network/network_computer_screen.svg" },
        { group: "network", label: "network_globe_back", source: "../assets/svg/network/network_globe_back.svg" },
        { group: "network", label: "network_globe_glass", source: "../assets/svg/network/network_globe_glass.svg" },
        { group: "network", label: "network_globe_grid", source: "../assets/svg/network/network_globe_grid.svg" },
        { group: "network", label: "network_lock_body", source: "../assets/svg/network/network_lock_body.svg" },
        { group: "network", label: "network_lock_shackle", source: "../assets/svg/network/network_lock_shackle.svg" },
        { group: "network", label: "network_shield_back", source: "../assets/svg/network/network_shield_back.svg" },
        { group: "network", label: "network_shield_check", source: "../assets/svg/network/network_shield_check.svg" },
        { group: "network", label: "network_shield_front", source: "../assets/svg/network/network_shield_front.svg" },
        { group: "network", label: "network_shield_inner", source: "../assets/svg/network/network_shield_inner.svg" },
        { group: "network", label: "network_shield_warning", source: "../assets/svg/network/network_shield_warning.svg" },
        { group: "maintenance", label: "maintenance_layer_back", source: "../assets/svg/maintenance/maintenance_layer_back.svg" },
        { group: "maintenance", label: "maintenance_layer_check", source: "../assets/svg/maintenance/maintenance_layer_check.svg" },
        { group: "maintenance", label: "maintenance_layer_edge", source: "../assets/svg/maintenance/maintenance_layer_edge.svg" },
        { group: "maintenance", label: "maintenance_layer_error", source: "../assets/svg/maintenance/maintenance_layer_error.svg" },
        { group: "maintenance", label: "maintenance_layer_highlight", source: "../assets/svg/maintenance/maintenance_layer_highlight.svg" },
        { group: "maintenance", label: "maintenance_layer_surface", source: "../assets/svg/maintenance/maintenance_layer_surface.svg" },
        { group: "maintenance", label: "maintenance_layer_warning", source: "../assets/svg/maintenance/maintenance_layer_warning.svg" },
        { group: "maintenance", label: "maintenance_snapshot_card", source: "../assets/svg/maintenance/maintenance_snapshot_card.svg" },
        { group: "maintenance", label: "maintenance_tool_spark", source: "../assets/svg/maintenance/maintenance_tool_spark.svg" },
        { group: "tools", label: "tools_claude", source: "../assets/svg/tools/tools_claude.svg" },
        { group: "tools", label: "tools_codex", source: "../assets/svg/tools/tools_codex.svg" },
        { group: "tools", label: "tools_gemini", source: "../assets/svg/tools/tools_gemini.svg" },
        { group: "tools", label: "tools_syncthing", source: "../assets/svg/tools/tools_syncthing.svg" }
    ]
    readonly property color previewBackground: lightBackground ? "#FFFFFF" : "#121318"
    readonly property color previewText: lightBackground ? "#15171D" : "#F6F7FA"
    readonly property real baseAssetSize: sizeMode === "minimum" ? 72 : sizeMode === "maximum" ? 120 : 96

    Rectangle { anchors.fill: parent; color: ThemeRoles.background }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: DesignMetrics.space24
        spacing: DesignMetrics.space16

        RowLayout {
            Layout.fillWidth: true
            Text { Layout.fillWidth: true; text: "YESKO Production SVG Asset QA"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.pageTitleText }
            VisualActionButton { text: root.lightBackground ? "Light canvas" : "Dark canvas"; kind: "tonal"; onClicked: root.lightBackground = !root.lightBackground }
            VisualActionButton { text: root.sizeMode; kind: "tonal"; onClicked: root.sizeMode = root.sizeMode === "minimum" ? "preferred" : root.sizeMode === "preferred" ? "maximum" : "minimum" }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: DesignMetrics.space8
            Image { source: root.templateSource; width: 44; height: 28; fillMode: Image.PreserveAspectFit; opacity: 0.72 }
            Text { text: "Loading · Success · Warning · Error"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
            Text { text: "Minimum / 1× · Preferred / 1.5× · Maximum / 2×"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
            Text { text: root.reducedMotion ? "Reduced motion" : "Motion preview"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: DesignMetrics.space8
            Text { text: "Scale"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
            Repeater {
                model: [1.0, 1.25, 1.5, 2.0]
                delegate: VisualActionButton {
                    required property var modelData
                    text: modelData + "×"
                    kind: root.previewScale === modelData ? "primary" : "tonal"
                    minimumButtonWidth: 58
                    onClicked: root.previewScale = modelData
                }
            }
            Item { Layout.fillWidth: true }
            Text { text: root.productionAssets.length + " production layers"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.secondaryText }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: gallery.implicitHeight + DesignMetrics.space24
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: ScrollBar {}

            GridLayout {
                id: gallery
                width: parent.width
                columns: Math.max(2, Math.floor(width / 190))
                columnSpacing: DesignMetrics.space12
                rowSpacing: DesignMetrics.space12

                Repeater {
                    model: root.productionAssets
                    delegate: Rectangle {
                        id: card
                        required property int index
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.minimumWidth: 160
                        Layout.preferredWidth: 184
                        Layout.preferredHeight: 190
                        radius: DesignMetrics.radiusSmallCard
                        color: root.previewBackground
                        border.width: 1
                        border.color: root.lightBackground ? "#22000000" : "#22FFFFFF"

                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            anchors.topMargin: DesignMetrics.space16
                            width: Math.min(parent.width - DesignMetrics.space24, root.baseAssetSize * root.previewScale)
                            height: Math.min(128, root.baseAssetSize * root.previewScale)
                            source: card.modelData.source
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                            mipmap: true
                            asynchronous: true
                        }
                        Column {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: DesignMetrics.space12
                            spacing: DesignMetrics.space2
                            Text { width: parent.width; text: card.modelData.label; color: root.previewText; font.pixelSize: DesignMetrics.labelText; elide: Text.ElideMiddle }
                            Text { text: card.modelData.group + " · " + root.sizeMode + " · " + root.previewScale + "×"; color: ThemeRoles.withAlpha(root.previewText, 0.64); font.pixelSize: DesignMetrics.technicalText }
                        }
                    }
                }
            }
        }
    }
}
