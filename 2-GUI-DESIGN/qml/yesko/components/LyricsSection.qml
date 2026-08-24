import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

Item {
    id: root

    required property var backend
    property var screenState: ({ modelData: Quickshell.screens[0], dashboard: true })

    Component.onDestruction: {
        if (FloatingLyrics.dragging && FloatingLyrics.dragFromDashboard
                && FloatingLyrics.screenName === root.screenState.modelData.name)
            FloatingLyrics.cancelDrag();
    }

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        RowLayout {
            id: titleRow

            Layout.bottomMargin: -Tokens.spacing.medium
            spacing: Tokens.spacing.medium
            z: 1

            MaterialIcon {
                Layout.topMargin: Math.round(fontInfo.pointSize * 0.12)
                text: "lyrics"
                fontStyle: Tokens.font.icon.medium
            }

            StyledText {
                id: lyricsTitle

                text: qsTr("Lyrics")
                font: Tokens.font.title.medium

                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    gesturePolicy: TapHandler.DragThreshold
                    onTapped: libraryMenu.open = !libraryMenu.open
                }

                DragHandler {
                    id: tearOffArea

                    target: null
                    acceptedButtons: Qt.LeftButton
                    cursorShape: active ? Qt.ClosedHandCursor : Qt.OpenHandCursor

                    onActiveChanged: {
                        if (active) {
                            libraryMenu.open = false;
                            const origin = titleRow.mapToItem(null, 0, 0);
                            FloatingLyrics.beginDashboardDrag(
                                root.screenState.modelData.name,
                                origin.x - lyricsTitle.Tokens.padding.medium,
                                origin.y - lyricsTitle.Tokens.padding.medium,
                                centroid.scenePressPosition.x,
                                centroid.scenePressPosition.y,
                                centroid.scenePosition.x,
                                centroid.scenePosition.y,
                                root.screenState.modelData.width,
                                root.screenState.modelData.height
                            );
                        } else {
                            Qt.callLater(() => {
                                if (!FloatingLyrics.dragging || !FloatingLyrics.dragFromDashboard)
                                    return;
                                FloatingLyrics.endDrag();
                                root.screenState.dashboard = false;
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

            LyricsInfo {}
        }

            YeskoLyricList {
            Layout.fillWidth: true
            Layout.fillHeight: true
        }

        SplitButton {
            Layout.alignment: Qt.AlignHCenter

            type: SplitButton.Tonal
            disabled: !Players.list.length
            active: menuItems.find(m => m.modelData === Players.active) ?? menuItems[0] ?? null
            menu.onItemSelected: item => Players.manualActive = (item as PlayerItem).modelData

            menuItems: playerList.instances
            fallbackIcon: "music_off"
            fallbackText: qsTr("No players")

            minLeftWidth: layout.width - expandBtn.implicitWidth - spacing
            label.Layout.maximumWidth: minLeftWidth - iconLabel.implicitWidth - textRow.spacing - textRow.anchors.horizontalCenterOffset / 2 - horizontalPadding * 2
            label.elide: Text.ElideRight

            stateLayer.disabled: true
            menuOnTop: true

            Variants {
                id: playerList

                model: Players.list

                PlayerItem {}
            }
        }
    }

    LyricsLibraryMenu {
        id: libraryMenu

        backend: root.backend
        x: root.width - width
        y: layout.y + titleRow.y + titleRow.height
        availableHeight: Math.max(0, root.height - y)
        z: 50
    }

    component PlayerItem: MenuItem {
        required property MprisPlayer modelData

        icon: modelData === Players.active ? "check" : ""
        text: Players.getIdentity(modelData)
        activeIcon: "animated_images"
    }
}
