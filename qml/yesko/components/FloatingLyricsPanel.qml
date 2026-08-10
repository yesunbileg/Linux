pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property ShellScreen screen
    required property real screenXOffset
    required property real screenYOffset

    readonly property bool onThisScreen: FloatingLyrics.screenName === screen.name
    readonly property bool acceptsInput: visible && !FloatingLyrics.dragFromDashboard

    visible: onThisScreen && FloatingLyrics.detached && !FloatingLyrics.dragFromDashboard
    enabled: acceptsInput

    x: FloatingLyrics.windowX - screenXOffset
    y: FloatingLyrics.windowY - screenYOffset
    width: Math.min(FloatingLyrics.windowWidth, screen.width)
    height: Math.min(FloatingLyrics.windowHeight, screen.height)

    color: FloatingLyrics.transparentBackground ? "transparent" : Colours.tPalette.m3surface
    radius: FloatingLyrics.transparentBackground ? 0 : Tokens.rounding.large
    border.width: FloatingLyrics.transparentBackground ? 0 : 1
    border.color: Colours.palette.m3outlineVariant
    clip: true
    opacity: 1

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.small

        RowLayout {
            id: titleRow

            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            MaterialIcon {
                Layout.topMargin: Math.round(fontInfo.pointSize * 0.12)
                text: "lyrics"
                fontStyle: Tokens.font.icon.medium
            }

            StyledText {
                id: lyricsTitle

                text: qsTr("Lyrics")
                font: Tokens.font.title.medium

                DragHandler {
                    id: moveHandler

                    target: null
                    acceptedButtons: Qt.LeftButton
                    cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                    onActiveChanged: {
                        if (active) {
                            FloatingLyrics.beginWindowDrag(
                                centroid.scenePressPosition.x,
                                centroid.scenePressPosition.y,
                                centroid.scenePosition.x,
                                centroid.scenePosition.y,
                                root.screen.width,
                                root.screen.height
                            );
                        } else {
                            Qt.callLater(() => {
                                if (FloatingLyrics.dragging && !FloatingLyrics.dragFromDashboard)
                                    FloatingLyrics.endDrag();
                            });
                        }
                    }
                    onCentroidChanged: {
                        if (active)
                            FloatingLyrics.moveDrag(centroid.scenePosition.x, centroid.scenePosition.y);
                    }
                    onCanceled: FloatingLyrics.cancelDrag()
                }
            }

            Item {
                Layout.fillWidth: true
            }

            MaterialIcon {
                id: closeIcon

                text: "close"
                color: closeMouse.containsMouse ? Colours.palette.m3onSurface : Colours.palette.m3onSurfaceVariant
                fontStyle: Tokens.font.icon.small

                MouseArea {
                    id: closeMouse

                    anchors.fill: parent
                    anchors.margins: -Tokens.padding.small
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: FloatingLyrics.hide()
                }
            }
        }

        Loader {
            id: lyricLoader

            Layout.fillWidth: true
            Layout.fillHeight: true

            active: root.visible
            sourceComponent: LegacyLyricList {}
        }

        Timer {
            interval: 200
            repeat: true
            running: root.visible && lyricLoader.item !== null
            onTriggered: lyricLoader.item?.syncCurrentLine()
        }
    }

    MouseArea {
        id: resizeHandle

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: 24
        height: 24
        z: 10
        acceptedButtons: Qt.LeftButton
        cursorShape: Qt.SizeFDiagCursor
        preventStealing: true
        hoverEnabled: true

        onPressed: {
            const point = resizeHandle.mapToItem(null, mouse.x, mouse.y);
            FloatingLyrics.beginResize(point.x, point.y, root.screen.width, root.screen.height);
        }
        onPositionChanged: {
            if (!pressed)
                return;
            const point = resizeHandle.mapToItem(null, mouse.x, mouse.y);
            FloatingLyrics.resizeTo(point.x, point.y);
        }
        onReleased: FloatingLyrics.endResize()
        onCanceled: FloatingLyrics.cancelResize()
    }

    Behavior on color {
        CAnim {}
    }
}
