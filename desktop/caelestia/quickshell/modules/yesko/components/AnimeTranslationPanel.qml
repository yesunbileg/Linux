pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property ShellScreen screen

    visible:
        AnimeEnglish.enabled
        && AnimeEnglish.overlayVisible
        && AnimeEnglish.translationVisible
        && AnimeEnglish.currentCue !== null
        && (!AnimeEnglish.screenName.length
            || AnimeEnglish.screenName === screen.name)

    readonly property real contentPadding:
        Tokens.padding.large

    readonly property real autoPanelWidth:
        Math.max(
            120,
            translationText.implicitWidth
            + contentPadding * 2
        )

    readonly property real expandedWidth:
        Math.min(
            autoPanelWidth,
            screen.width
        )

    readonly property real expandedHeight:
        Math.min(
            AnimeEnglish.translationHeight,
            screen.height
        )

    readonly property bool dragging:
        AnimeEnglish.activeDragPanel === "translation"

    readonly property real dragDiameter: 38

    // Before the first centre-state save, preserve the exact old
    // visible position. Then initialise its real visual centre.
    x:
        AnimeEnglish.translationCenterReady
            ? AnimeEnglish.translationCenterX - width / 2
            : Math.min(
                AnimeEnglish.translationX,
                Math.max(0, screen.width - width)
            )

    y:
        AnimeEnglish.translationCenterReady
            ? AnimeEnglish.translationCenterY - height / 2
            : AnimeEnglish.translationY

    // Cue width changes expand equally left + right from centre.
    width:
        dragging
            ? dragDiameter
            : expandedWidth

    // During drag the whole popup collapses to the same circle.
    height:
        dragging
            ? dragDiameter
            : expandedHeight

    radius:
        dragging
            ? dragDiameter / 2
            : Tokens.rounding.large

    Behavior on width {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    Behavior on height {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    Behavior on radius {
        NumberAnimation {
            duration: 180
            easing.type: Easing.OutCubic
        }
    }

    color: Qt.rgba(
        Colours.tPalette.m3surface.r,
        Colours.tPalette.m3surface.g,
        Colours.tPalette.m3surface.b,
        0.82
    )

    border.width: 1
    border.color: Colours.palette.m3outlineVariant
    clip: true

    StyledText {
        id: translationText

        anchors.fill: parent
        anchors.margins: Tokens.padding.large

        text:
            AnimeEnglish.plainSrtMode
                ? (AnimeEnglish.currentCue?.english ?? "")
                : (AnimeEnglish.currentCue?.mongolian ?? "")

        color: Colours.palette.m3onSurface

        font.family: Tokens.font.body.large.family
        font.weight: Tokens.font.body.large.weight
        font.pointSize:
            Tokens.font.body.large.pointSize
            * AnimeEnglish.translationFontScale

        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter

        wrapMode: Text.NoWrap

        opacity:
            root.dragging
                ? 0
                : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 100
            }
        }
    }

    function ensureCenter(): void {
        if (!visible || AnimeEnglish.translationCenterReady)
            return;

        AnimeEnglish.initializeTranslationCenter(
            root.x + root.width / 2,
            root.y + root.height / 2
        );
    }

    Component.onCompleted:
        Qt.callLater(root.ensureCenter)

    onVisibleChanged: {
        if (visible)
            Qt.callLater(root.ensureCenter);
    }

    /*
     * CURSOR
     *
     * HoverHandler owns the normal hover cursor.
     * PointHandler tracks the mouse press immediately without
     * interfering with DragHandler's exclusive drag grab.
     */
    HoverHandler {
        id: moveHover

        enabled: !resizeHover.hovered

        cursorShape:
            movePress.active
                ? Qt.ClosedHandCursor
                : Qt.OpenHandCursor
    }

    PointHandler {
        id: movePress

        acceptedButtons: Qt.LeftButton
    }

    DragHandler {
        id: moveHandler

        target: null
        acceptedButtons: Qt.LeftButton

        cursorShape: Qt.ClosedHandCursor

        onActiveChanged: {
            if (active) {
                AnimeEnglish.beginTranslationDrag(
                    centroid.scenePosition.x,
                    centroid.scenePosition.y,
                    root.x + root.width / 2,
                    root.y + root.height / 2
                );
            } else {
                AnimeEnglish.endDrag("translation");
            }
        }

        onCentroidChanged: {
            if (active) {
                AnimeEnglish.dragTranslationTo(
                    centroid.scenePosition.x,
                    centroid.scenePosition.y,
                    root.screen.width,
                    root.screen.height,
                    root.expandedWidth,
                    root.expandedHeight
                );
            }
        }
    }

    MouseArea {
        id: resizeHandle

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        height: 18
        z: 20
        enabled: !root.dragging
        visible: !root.dragging

        acceptedButtons: Qt.LeftButton
        preventStealing: true
        hoverEnabled: true

        HoverHandler {
            id: resizeHover
            cursorShape: Qt.SizeVerCursor
        }

        onPressed: {
            const point = resizeHandle.mapToItem(
                null,
                mouse.x,
                mouse.y
            );

            AnimeEnglish.beginResize(
                "translation",
                point.x,
                point.y
            );
        }

        onPositionChanged: {
            if (!pressed)
                return;

            const point = resizeHandle.mapToItem(
                null,
                mouse.x,
                mouse.y
            );

            AnimeEnglish.resizeTranslationTo(
                point.x,
                point.y,
                root.screen.width,
                root.screen.height
            );
        }

        onReleased:
            AnimeEnglish.endResize("translation")

        onCanceled:
            AnimeEnglish.endResize("translation")
    }
}
