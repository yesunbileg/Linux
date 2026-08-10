pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

FloatingWindow {
    id: root

    required property var backend
    property bool closeFromFactory
    property real resizeStartWidth
    property real resizeStartHeight
    property real resizePressX
    property real resizePressY
    property bool resizing

    color: "transparent"
    surfaceFormat.opaque: false
    implicitWidth: 420
    implicitHeight: 360
    minimumSize.width: 280
    minimumSize.height: 220
    title: "YESKO Lyrics"
    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name

    function saveGeometry(): void {
        const geometry = root.backend.moduleData("media").geometry ?? {};
        root.backend.runAction("media", "geometry_set", {
            x: Number(geometry.x ?? 820),
            y: Number(geometry.y ?? 96),
            width: Math.round(root.width),
            height: Math.round(root.height)
        });
    }

    Component.onCompleted: {
        const geometry = root.backend.moduleData("media").geometry ?? {};
        root.width = Number(geometry.width ?? 420);
        root.height = Number(geometry.height ?? 360);
    }

    onVisibleChanged: {
        if (!visible) {
            LyricsWindowFactory.windowClosed(root);
            if (!root.closeFromFactory && !root.backend.busy)
                root.backend.runAction("media", "hide", {});
        }
    }

    StyledRect {
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        color: root.backend.moduleData("media").transparent_background === true
            ? "transparent" : Colours.tPalette.m3surfaceContainer
        radius: Tokens.rounding.large
        border.width: root.backend.moduleData("media").transparent_background === true ? 0 : 1
        border.color: Colours.palette.m3outlineVariant

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.medium
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                MaterialIcon {
                    text: "lyrics"
                    color: Colours.palette.m3primary
                    fontStyle: Tokens.font.icon.medium
                }

                StyledText {
                    Layout.fillWidth: true
                    text: "Lyrics"
                    font: Tokens.font.title.medium

                    DragHandler {
                        target: null
                        acceptedButtons: Qt.LeftButton
                        cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                        onActiveChanged: if (active) root.startSystemMove()
                    }
                }

                IconButton {
                    icon: "close"
                    type: IconButton.Text
                    activeFocusOnTab: true
                    Accessible.name: "Hide lyrics"
                    onClicked: root.backend.runAction("media", "hide", {})
                }
            }

            LyricsList {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }

        MouseArea {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            width: 26
            height: 26
            cursorShape: Qt.SizeFDiagCursor
            onPressed: {
                root.resizing = true;
                root.resizeStartWidth = root.width;
                root.resizeStartHeight = root.height;
                root.resizePressX = mouse.x;
                root.resizePressY = mouse.y;
            }
            onPositionChanged: {
                if (pressed) {
                    root.width = Math.max(root.minimumSize.width, root.resizeStartWidth + mouse.x - root.resizePressX);
                    root.height = Math.max(root.minimumSize.height, root.resizeStartHeight + mouse.y - root.resizePressY);
                }
            }
            onReleased: {
                root.resizing = false;
                if (!root.backend.busy)
                    root.saveGeometry();
            }
            onCanceled: root.resizing = false
        }
    }

    Component.onDestruction: LyricsWindowFactory.windowClosed(root)
}
