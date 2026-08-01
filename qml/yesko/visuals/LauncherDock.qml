pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.components
import qs.modules.yesko.design

Item {
    id: root

    property var availability: ({})
    property string activeAction: ""
    property bool busy: false
    property bool reducedMotion: MotionTokens.reducedMotion
    signal launchRequested(string action)

    readonly property list<var> launchers: [
        { id: "syncthing", label: "Syncthing", action: "syncthing", icon: "../assets/svg/tools/tools_syncthing.svg" },
        { id: "codex", label: "Codex", action: "ai_codex", icon: "../assets/svg/tools/tools_codex.svg" },
        { id: "claude", label: "Claude", action: "ai_claude", icon: "../assets/svg/tools/tools_claude.svg" },
        { id: "gemini", label: "Gemini", action: "ai_gemini", icon: "../assets/svg/tools/tools_gemini.svg" }
    ]
    readonly property int dockColumns: width < 720 ? 2 : 4
    implicitHeight: dockColumns === 4 ? 156 : 280

    GridLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width, root.dockColumns === 4 ? 4 * 170 + 3 * DesignMetrics.space16 : 2 * 180 + DesignMetrics.space16)
        columns: root.dockColumns
        columnSpacing: DesignMetrics.space16
        rowSpacing: DesignMetrics.space16

        Repeater {
            model: root.launchers
            delegate: Item {
                id: tile
                required property int index
                required property var modelData
                readonly property bool available: root.availability?.[modelData.id] === true
                readonly property bool running: root.busy && root.activeAction === modelData.action

                Layout.fillWidth: true
                Layout.minimumWidth: 150
                Layout.preferredWidth: 170
                Layout.maximumWidth: 180
                Layout.preferredHeight: 124
                activeFocusOnTab: tile.available && !root.busy
                enabled: tile.available && !root.busy
                opacity: tile.available ? 1 : 0.50
                scale: press.pressed && !root.reducedMotion ? MotionTokens.pressedScale : 1
                y: hover.hovered && tile.enabled && !root.reducedMotion ? -2 : 0

                Accessible.role: Accessible.Button
                Accessible.name: modelData.label
                Accessible.description: tile.available ? "Open " + modelData.label : modelData.label + " is not installed"
                Accessible.focusable: tile.enabled
                Accessible.onPressAction: tile.activate()

                function activate(): void {
                    if (tile.enabled)
                        root.launchRequested(modelData.action);
                }

                Rectangle {
                    anchors.fill: parent
                    radius: DesignMetrics.radiusSmallCard
                    color: tile.activeFocus ? ThemeRoles.accentContainer : ThemeRoles.surfaceHigh
                    border.width: tile.activeFocus ? 2 : 1
                    border.color: tile.activeFocus ? ThemeRoles.accent : ThemeRoles.cardBorder

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: parent.height * 0.45
                        radius: parent.radius
                        color: ThemeRoles.cardTopHighlight
                        opacity: 0.46
                    }
                }

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: DesignMetrics.space8
                    Image {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 48
                        Layout.preferredHeight: 48
                        source: tile.modelData.icon
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        y: hover.hovered && tile.enabled && !root.reducedMotion ? -2 : 0
                        Behavior on y { NumberAnimation { duration: root.reducedMotion ? MotionTokens.reducedFade : 120; easing.type: MotionTokens.easingStandard } }
                    }
                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: tile.modelData.label
                        color: ThemeRoles.textPrimary
                        font.pixelSize: DesignMetrics.bodyText
                        font.weight: Font.DemiBold
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: DesignMetrics.space6
                        Rectangle {
                            width: 8
                            height: 8
                            radius: 4
                            color: tile.running ? ThemeRoles.accent : tile.available ? ThemeRoles.success : ThemeRoles.outline
                        }
                        Text {
                            text: tile.running ? "Opening…" : tile.available ? "Installed" : "Not installed"
                            color: tile.available ? ThemeRoles.textSecondary : ThemeRoles.error
                            font.pixelSize: DesignMetrics.labelText
                        }
                    }
                }

                HoverHandler { id: hover; enabled: tile.enabled }
                TapHandler { id: press; enabled: tile.enabled; onTapped: tile.activate() }
                Keys.onPressed: event => {
                    if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && tile.enabled) {
                        tile.activate();
                        event.accepted = true;
                    }
                }
                Behavior on scale { NumberAnimation { duration: root.reducedMotion ? 0 : (press.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred); easing.type: MotionTokens.easingStandard } }
                Behavior on y { NumberAnimation { duration: root.reducedMotion ? MotionTokens.reducedFade : 120; easing.type: MotionTokens.easingStandard } }
            }
        }
    }
}
