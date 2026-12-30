pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root

    required property ShellScreen screen
    required property var backend

    property bool starPending: false

    visible:
        AnimeEnglish.enabled
        && AnimeEnglish.overlayVisible
        && AnimeEnglish.studyVisible
        && !AnimeEnglish.plainSrtMode
        && AnimeEnglish.currentCue !== null
        && (!AnimeEnglish.screenName.length
            || AnimeEnglish.screenName === screen.name)

    readonly property real expandedWidth:
        Math.min(
            AnimeEnglish.studyWidth,
            screen.width
        )

    readonly property real expandedHeight:
        Math.min(
            autoPanelHeight,
            screen.height
        )

    readonly property bool dragging:
        AnimeEnglish.activeDragPanel === "study"

    readonly property real dragDiameter: 38

    x:
        AnimeEnglish.studyCenterReady
            ? AnimeEnglish.studyCenterX - width / 2
            : AnimeEnglish.studyX

    y:
        AnimeEnglish.studyCenterReady
            ? AnimeEnglish.studyCenterY - height / 2
            : Math.min(
                AnimeEnglish.studyY,
                Math.max(0, screen.height - height)
            )

    width:
        dragging
            ? dragDiameter
            : expandedWidth

    // Cue row changes expand equally upward + downward.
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
        0.86
    )

    border.width: 1
    border.color: Colours.palette.m3outlineVariant
    clip: true

    readonly property var cue:
        AnimeEnglish.currentCue

    readonly property var vocabulary:
        cue?.vocabulary ?? []

    readonly property var grammar:
        cue?.grammar ?? []

    readonly property real splitRatio: 0.40
    readonly property real rowPadding: 12

    readonly property real autoPanelHeight:
        Math.max(
            76,
            12
            + header.height
            + rowsColumn.height
            + 12
        )

    function ensureCenter(): void {
        if (!visible || AnimeEnglish.studyCenterReady)
            return;

        AnimeEnglish.initializeStudyCenter(
            root.x + root.width / 2,
            root.y + root.height / 2
        );
    }

    function toggleStar(): void {
        if (!root.cue || root.starPending || root.backend.busy)
            return;

        const nextStarred = !AnimeEnglish.currentCueStarred;

        root.backend.runAction(
            "anime",
            "star_set",
            {
                learning_file: AnimeEnglish.learningFile,
                cue_json: JSON.stringify(root.cue),
                starred: nextStarred ? "true" : "false"
            }
        );

        root.starPending = root.backend.busy;
    }

    Component.onCompleted:
        Qt.callLater(root.ensureCenter)

    onVisibleChanged: {
        if (visible)
            Qt.callLater(root.ensureCenter);
    }

    /*
     * HEADER
     * Fixed height — no Layout.fillHeight.
     */
    Item {
        id: header

        opacity: root.dragging ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 100
            }
        }

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 12

        height: 52

        StyledText {
            anchors.left: parent.left
            anchors.right: headerDivider.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 10
            anchors.rightMargin: 10

            text: "🧩 Үг, хэллэг"
            color: Colours.palette.m3onSurface
            font: Tokens.font.title.small
            wrapMode: Text.Wrap
        }

        Rectangle {
            id: headerDivider

            x: Math.round(parent.width * root.splitRatio)
            width: 1

            anchors.top: parent.top
            anchors.bottom: parent.bottom

            color: Colours.palette.m3outlineVariant
        }

        StyledText {
            anchors.left: headerDivider.right
            anchors.right: starButton.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 14
            anchors.rightMargin: 8

            text: "📘 Маш энгийн тайлбар"
            color: Colours.palette.m3onSurface
            font: Tokens.font.title.small
            wrapMode: Text.Wrap
        }

        IconButton {
            id: starButton

            anchors.right: parent.right
            anchors.rightMargin: 4
            anchors.verticalCenter: parent.verticalCenter

            icon:
                AnimeEnglish.currentCueStarred
                    ? "star"
                    : "star_outline"

            type: IconButton.Tonal
            isToggle: true
            checked: AnimeEnglish.currentCueStarred

            disabled:
                root.cue === null
                || root.starPending
                || root.backend.busy

            activeFocusOnTab: true

            Accessible.role: Accessible.Button
            Accessible.name:
                AnimeEnglish.currentCueStarred
                    ? "Remove Anime English star"
                    : "Star Anime English sentence"

            ToolTip.visible: hovered
            ToolTip.text:
                root.starPending
                    ? "Saving…"
                    : (
                        AnimeEnglish.currentCueStarred
                            ? "Remove saved sentence"
                            : "Save sentence"
                    )

            onClicked: root.toggleStar()

            Keys.onSpacePressed: event => {
                root.toggleStar();
                event.accepted = true;
            }

            Keys.onReturnPressed: event => {
                root.toggleStar();
                event.accepted = true;
            }
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom

            height: 1
            color: Colours.palette.m3outlineVariant
        }
    }

    Connections {
        target: root.backend

        function onOperationFinished(): void {
            if (!root.starPending)
                return;

            const result = root.backend.lastResult ?? {};

            if (result.module !== "anime"
                    || result.action !== "star_set")
                return;

            root.starPending = false;

            if (result.ok === true)
                AnimeEnglish.applyStarResult(result);
        }
    }

    /*
     * TABLE BODY
     */
    Flickable {
        id: tableFlick

        opacity: root.dragging ? 0 : 1

        Behavior on opacity {
            NumberAnimation {
                duration: 100
            }
        }

        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right

        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.bottomMargin: 12

        contentWidth: width
        contentHeight: rowsColumn.height

        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: rowsColumn

            width: tableFlick.width
            height: childrenRect.height
            spacing: 0

            Repeater {
                model:
                    root.vocabulary.length
                    + root.grammar.length

                Item {
                    id: tableRow

                    required property int index

                    readonly property bool grammarRow:
                        index >= root.vocabulary.length

                    readonly property var rowData:
                        grammarRow
                            ? root.grammar[
                                index
                                - root.vocabulary.length
                            ]
                            : root.vocabulary[index]

                    readonly property string leftValue:
                        grammarRow
                            ? "📘 " + (rowData?.pattern ?? "")
                            : (rowData?.english ?? "")

                    readonly property string rightValue:
                        grammarRow
                            ? (rowData?.explanation ?? "")
                            : (rowData?.mongolian ?? "")

                    width: rowsColumn.width

                    height:
                        Math.max(
                            leftText.implicitHeight,
                            rightText.implicitHeight
                        )
                        + root.rowPadding * 2

                    StyledText {
                        id: leftText

                        x: root.rowPadding
                        y: root.rowPadding

                        width:
                            tableRow.width
                            * root.splitRatio
                            - root.rowPadding * 2

                        text: tableRow.leftValue

                        color: Colours.palette.m3onSurface

                        font.family:
                            Tokens.font.body.medium.family

                        font.weight:
                            Font.DemiBold

                        font.pointSize:
                            Tokens.font.body.medium.pointSize
                            * AnimeEnglish.studyFontScale

                        wrapMode: Text.Wrap
                    }

                    Rectangle {
                        x:
                            Math.round(
                                tableRow.width
                                * root.splitRatio
                            )

                        width: 1

                        anchors.top: parent.top
                        anchors.bottom: parent.bottom

                        color:
                            Colours.palette.m3outlineVariant
                    }

                    StyledText {
                        id: rightText

                        x:
                            tableRow.width
                            * root.splitRatio
                            + root.rowPadding

                        y: root.rowPadding

                        width:
                            tableRow.width
                            * (1 - root.splitRatio)
                            - root.rowPadding * 2

                        text: tableRow.rightValue

                        color: Colours.palette.m3onSurface

                        font.family:
                            Tokens.font.body.medium.family

                        font.weight:
                            Tokens.font.body.medium.weight

                        font.pointSize:
                            Tokens.font.body.medium.pointSize
                            * AnimeEnglish.studyFontScale

                        wrapMode: Text.Wrap
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom

                        height: 1

                        color:
                            Colours.palette.m3outlineVariant
                    }
                }
            }
        }
    }

    /*
     * MOVE
     */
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
                AnimeEnglish.beginStudyDrag(
                    centroid.scenePosition.x,
                    centroid.scenePosition.y,
                    root.x + root.width / 2,
                    root.y + root.height / 2
                );
            } else {
                AnimeEnglish.endDrag("study");
            }
        }

        onCentroidChanged: {
            if (active) {
                AnimeEnglish.dragStudyTo(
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

    /*
     * RESIZE — bottom-right corner
     */
    MouseArea {
        id: resizeHandle

        anchors.top: parent.top
        anchors.right: parent.right
        anchors.bottom: parent.bottom

        width: 18
        z: 20
        enabled: !root.dragging
        visible: !root.dragging

        acceptedButtons: Qt.LeftButton
        preventStealing: true
        hoverEnabled: true

        HoverHandler {
            id: resizeHover
            cursorShape: Qt.SizeHorCursor
        }

        onPressed: {
            const point = resizeHandle.mapToItem(
                null,
                mouse.x,
                mouse.y
            );

            AnimeEnglish.beginResize(
                "study",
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

            AnimeEnglish.resizeStudyTo(
                point.x,
                point.y,
                root.screen.width,
                root.screen.height
            );
        }

        onReleased:
            AnimeEnglish.endResize("study")

        onCanceled:
            AnimeEnglish.endResize("study")
    }
}
