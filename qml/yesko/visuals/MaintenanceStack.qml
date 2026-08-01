pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.design

Item {
    id: root

    property var operation: ({})
    property bool pageActive: visible
    property bool reducedMotion: MotionTokens.reducedMotion

    readonly property list<string> stageKeys: ["authentication", "snapshot", "preflight", "update", "reapply", "verify"]
    readonly property list<string> stageLabels: ["Authorization", "Backup", "Compatibility", "Caelestia", "YESKO", "Verification"]
    readonly property list<string> stageIcons: ["lock", "backup", "fact_check", "system_update", "extension", "verified"]
    readonly property real geometryScale: DesignMetrics.clamp(Math.min(width / 620, height / 500), 0.82, 1.16)
    readonly property real layerWidth: DesignMetrics.clamp(380 * geometryScale, 320, 440)
    readonly property real layerHeight: DesignMetrics.clamp(64 * geometryScale, 56, 74)
    readonly property real layerOverlap: DesignMetrics.clamp(20 * geometryScale, 18, 22)
    readonly property real layerStep: layerHeight - layerOverlap
    readonly property real perspectiveX: DesignMetrics.clamp(5 * geometryScale, 4, 6)
    readonly property real perspectiveY: DesignMetrics.clamp(16 * geometryScale, 14, 18)
    readonly property real stackHeight: layerHeight + layerStep * (stageKeys.length - 1) + perspectiveY
    readonly property bool isFullUpdate: operation?.module === "updates" && operation?.action === "run"

    function stateFor(index: int): string {
        if (!root.isFullUpdate)
            return "waiting";
        const key = root.stageKeys[index];
        const explicit = String(root.operation?.stageStates?.[key] ?? "");
        if (explicit.length)
            return explicit;
        const step = Number(root.operation?.stepIndex ?? 0);
        const terminal = String(root.operation?.state ?? "");
        if (step > 0) {
            if (index + 1 < step)
                return "success";
            if (index + 1 === step)
                return terminal === "error" ? "error"
                     : terminal === "cancelled" ? "cancelled"
                     : terminal === "warning" ? "warning"
                     : terminal === "success" ? "success"
                     : "running";
        }
        if (terminal === "cancelled" && index === 0)
            return "cancelled";
        return "waiting";
    }

    function colourFor(state: string): color {
        if (state === "success") return ThemeRoles.success;
        if (state === "warning") return ThemeRoles.warning;
        if (state === "error") return ThemeRoles.error;
        if (state === "cancelled") return ThemeRoles.outline;
        if (state === "running") return ThemeRoles.accent;
        return ThemeRoles.outlineVariant;
    }

    function assetFor(state: string): string {
        if (state === "success") return "../assets/svg/maintenance/maintenance_layer_check.svg";
        if (state === "warning") return "../assets/svg/maintenance/maintenance_layer_warning.svg";
        if (state === "error") return "../assets/svg/maintenance/maintenance_layer_error.svg";
        return "";
    }

    ColumnLayout {
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.topMargin: DesignMetrics.space12
        spacing: DesignMetrics.space2

        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.isFullUpdate && Number(root.operation?.stepCount ?? 0) > 0
                  ? "Step " + Number(root.operation.stepIndex ?? 0) + " of " + Number(root.operation.stepCount)
                  : "Safe update workflow"
            color: ThemeRoles.textPrimary
            font.pixelSize: DesignMetrics.sectionTitleText
            font.weight: Font.DemiBold
        }
        Text {
            Layout.alignment: Qt.AlignHCenter
            text: root.isFullUpdate ? String(root.operation?.summary ?? root.operation?.stage ?? "Preparing")
                                    : "Backup, verify, update, restore, then check"
            color: ThemeRoles.textSecondary
            font.pixelSize: DesignMetrics.secondaryText
            elide: Text.ElideRight
            width: Math.min(root.width - DesignMetrics.space40, 480)
            horizontalAlignment: Text.AlignHCenter
        }
    }

    Item {
        id: stack
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: DesignMetrics.space24
        width: root.layerWidth + root.perspectiveX * (root.stageKeys.length - 1) + DesignMetrics.space24
        height: root.stackHeight

        Repeater {
            id: layerRepeater
            model: root.stageKeys

            delegate: Item {
                id: layer
                required property int index
                required property string modelData
                readonly property string stageState: root.stateFor(index)
                readonly property color stateColour: root.colourFor(stageState)
                readonly property bool running: stageState === "running"

                width: root.layerWidth
                height: root.layerHeight
                x: (stack.width - root.layerWidth) / 2 + index * root.perspectiveX
                y: index * root.layerStep + (stageState === "success" ? 3 : 0)
                opacity: stageState === "waiting" ? 0.55 : 1
                z: index

                Accessible.role: Accessible.StaticText
                Accessible.name: root.stageLabels[index] + ". " + stageState

                Image {
                    anchors.fill: parent
                    source: "../assets/svg/maintenance/maintenance_layer_back.svg"
                    fillMode: Image.Stretch
                    smooth: true
                }
                Image {
                    anchors.fill: parent
                    source: "../assets/svg/maintenance/maintenance_layer_surface.svg"
                    fillMode: Image.Stretch
                    smooth: true
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: DesignMetrics.radiusSmallCard
                    color: ThemeRoles.withAlpha(layer.stateColour, layer.running ? 0.16 : layer.stageState === "waiting" ? 0.02 : 0.10)
                    border.width: layer.stageState === "waiting" ? 1 : 2
                    border.color: ThemeRoles.withAlpha(layer.stateColour, layer.stageState === "waiting" ? 0.28 : 0.82)
                }
                Image {
                    anchors.fill: parent
                    source: "../assets/svg/maintenance/maintenance_layer_edge.svg"
                    fillMode: Image.Stretch
                    smooth: true
                    opacity: 0.78
                }
                Image {
                    anchors.fill: parent
                    source: "../assets/svg/maintenance/maintenance_layer_highlight.svg"
                    fillMode: Image.Stretch
                    smooth: true
                    opacity: 0.72
                }

                RowLayout {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: DesignMetrics.space24
                    anchors.rightMargin: DesignMetrics.space20
                    spacing: DesignMetrics.space12

                    Rectangle {
                        Layout.preferredWidth: 36
                        Layout.preferredHeight: 36
                        radius: 18
                        color: ThemeRoles.withAlpha(layer.stateColour, layer.stageState === "waiting" ? 0.10 : 0.22)
                        MaterialIcon {
                            anchors.centerIn: parent
                            text: root.stageIcons[layer.index]
                            color: layer.stageState === "waiting" ? ThemeRoles.textSecondary : layer.stateColour
                            fontStyle: Tokens.font.icon.medium
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.stageLabels[layer.index]
                        color: ThemeRoles.textPrimary
                        font.pixelSize: DesignMetrics.bodyText
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    Text {
                        text: layer.stageState === "not_checked" ? "Waiting"
                            : layer.stageState.charAt(0).toUpperCase() + layer.stageState.slice(1)
                        color: layer.stageState === "waiting" ? ThemeRoles.textSecondary : layer.stateColour
                        font.pixelSize: DesignMetrics.labelText
                        font.weight: Font.DemiBold
                    }
                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 14
                        visible: statusGlyph.source.toString().length > 0
                        color: layer.stateColour
                        Image {
                            id: statusGlyph
                            anchors.centerIn: parent
                            width: 20
                            height: 20
                            source: root.assetFor(layer.stageState)
                            fillMode: Image.PreserveAspectFit
                            smooth: true
                        }
                    }
                    MaterialIcon {
                        visible: layer.stageState === "cancelled"
                        text: "cancel"
                        color: ThemeRoles.textSecondary
                        fontStyle: Tokens.font.icon.medium
                    }
                    MaterialIcon {
                        visible: layer.running
                        text: "progress_activity"
                        color: ThemeRoles.accent
                        fontStyle: Tokens.font.icon.medium
                        RotationAnimation on rotation {
                            running: layer.visible && layer.running && root.pageActive && !root.reducedMotion
                            from: 0
                            to: 360
                            duration: 900
                            loops: Animation.Infinite
                        }
                    }
                }

                Image {
                    id: spark
                    width: 34
                    height: 34
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.rightMargin: 4
                    anchors.topMargin: -8
                    visible: layer.running
                    source: "../assets/svg/maintenance/maintenance_tool_spark.svg"
                    opacity: root.reducedMotion ? 0.72 : 0.35
                    SequentialAnimation on opacity {
                        running: spark.visible && root.pageActive && !root.reducedMotion
                        loops: Animation.Infinite
                        NumberAnimation { to: 0.92; duration: 520; easing.type: MotionTokens.easingStandard }
                        NumberAnimation { to: 0.35; duration: 620; easing.type: MotionTokens.easingStandard }
                    }
                }

                Behavior on y {
                    NumberAnimation { duration: MotionTokens.duration(180); easing.type: MotionTokens.easingStandard }
                }
                Behavior on opacity {
                    NumberAnimation { duration: MotionTokens.duration(160); easing.type: MotionTokens.easingStandard }
                }
            }
        }
    }
}
