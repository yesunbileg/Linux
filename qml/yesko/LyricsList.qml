pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.containers
import qs.services

Item {
    id: root

    property bool refreshFlag

    function syncCurrentLine(): void {
        const index = Lyrics.indexForTime(Players.active?.position ?? 0);
        if (lyrics.currentIndex === index)
            return;
        lyrics.currentIndex = index;
        lyrics.positionViewAtIndex(index, ListView.Center);
    }

    state: {
        refreshFlag;
        if (Lyrics.hasLyrics)
            return "ready";
        if (Lyrics.loading)
            return "loading";
        return "empty";
    }

    StyledListView {
        id: lyrics
        anchors.fill: parent
        model: Lyrics.lyrics
        spacing: Tokens.spacing.small
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: (height - (currentItem?.implicitHeight ?? 0)) / 2
        preferredHighlightEnd: (height + (currentItem?.implicitHeight ?? 0)) / 2
        onModelChanged: root.syncCurrentLine()

        delegate: StyledText {
            required property string modelData
            required property int index
            width: lyrics.width
            text: modelData || ". . ."
            color: ListView.isCurrentItem ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.WrapAtWordBoundaryOrAnywhere
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: Players.active && (Players.active.position = Lyrics.timeForIndex(index))
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.state !== "ready"
        text: root.state === "loading" ? "Loading lyrics…" : "No lyrics found"
        color: Colours.palette.m3onSurfaceVariant
        font: Tokens.font.body.medium
    }

    Connections {
        target: Lyrics
        function onHasLyricsChanged(): void { root.refreshFlag = !root.refreshFlag; root.syncCurrentLine(); }
    }

    Connections {
        target: Players.active
        function onPositionChanged(): void { root.syncCurrentLine(); }
    }

    Component.onCompleted: root.syncCurrentLine()
}
