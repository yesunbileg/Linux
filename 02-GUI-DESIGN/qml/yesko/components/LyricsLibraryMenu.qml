pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls as QQC
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

Item {
    id: root

    required property var backend
    property bool open
    property bool sourceOpen
    property bool timingOpen
    property real availableHeight: 480
    property string actionSource: ""
    readonly property real padding: Tokens.padding.medium
    readonly property string selectedBackend: LyricsBackend.toString(Lyrics.selectedCandidate.backend)
    readonly property bool busy: backend.busy && backend.operationModule === "media"
    readonly property var mediaResult: String(backend.lastResult?.action ?? "").startsWith("library_")
        ? backend.lastResult : ({})
    readonly property string actionState: root.busy ? "loading" : (root.mediaResult.state ?? "idle")
    readonly property string actionMessage: root.busy
        ? root.actionSource + ": Working…"
        : (root.mediaResult.humanSummary ?? "")

    function trackParams(): var {
        return {
            artist: Lyrics.trackArtist || "Unknown Artist",
            title: Lyrics.trackTitle || "Unknown Title"
        };
    }

    function run(source: string, action: string, values: var): void {
        if (root.busy || root.backend.busy)
            return;
        root.actionSource = source;
        const params = Object.assign(root.trackParams(), values ?? {});
        root.backend.runAction("media", action, params);
    }

    function importFile(): void { run("Local", "library_import", {}); }
    function pasteLyrics(): void { run("Local", "library_paste", {}); }
    function youtubeCaptions(): void { run("YouTube", "library_youtube", {}); }
    function saveCurrent(): void {
        run("Original", "library_save", {
            backend: LyricsBackend.toString(Lyrics.selectedCandidate.backend),
            candidate_id: Lyrics.selectedCandidate.id || ""
        });
    }
    function openLibrary(): void { run("Library", "library_open", {}); }
    function refresh(): void { Lyrics.refresh(); }

    implicitWidth: 360
    implicitHeight: Math.min(root.availableHeight, 480, menuContent.implicitHeight + root.padding * 2)
    visible: opacity > 0
    opacity: root.open ? 1 : 0
    scale: root.open ? 1 : 0.96
    transformOrigin: Item.TopRight
    z: open ? 50 : 0

    StyledRect {
        id: popup

        anchors.fill: parent
        clip: true

        color: Colours.palette.m3surfaceContainerHighest
        radius: Tokens.rounding.large
        border.width: 1
        border.color: Colours.palette.m3outlineVariant

        Flickable {
            anchors.fill: parent
            anchors.margins: root.padding
            contentWidth: width
            contentHeight: menuContent.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            QQC.ScrollBar.vertical: QQC.ScrollBar {
                policy: QQC.ScrollBar.AsNeeded
            }

            ColumnLayout {
                id: menuContent

                width: parent.width
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Tokens.spacing.extraSmall

                    StyledText {
                        Layout.fillWidth: true
                        text: qsTr("Lyrics library")
                        font: Tokens.font.title.medium
                    }

                    StyledText {
                        text: root.busy ? qsTr("Working…") : root.selectedBackend
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.small
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.bottomMargin: Tokens.spacing.extraSmall
                    text: Lyrics.trackArtist || Lyrics.trackTitle
                        ? qsTr("%1 — %2").arg(Lyrics.trackArtist || qsTr("Unknown artist")).arg(Lyrics.trackTitle || qsTr("Unknown title"))
                        : qsTr("No active track")
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                    font: Tokens.font.body.small
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.actionState !== "idle"
                    text: root.actionMessage
                    color: root.actionState === "error"
                        ? Colours.palette.m3error
                        : root.actionState === "success"
                            ? Colours.palette.m3primary
                            : Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideRight
                    font: Tokens.font.body.small
                }

                ActionRow {
                    Layout.topMargin: Tokens.spacing.extraSmall
                    icon: FloatingLyrics.transparentBackground ? "toggle_on" : "toggle_off"
                    text: qsTr("Transparent background")
                    subtext: FloatingLyrics.transparentBackground ? qsTr("On") : qsTr("Off")
                    onTriggered: FloatingLyrics.setTransparentBackground(!FloatingLyrics.transparentBackground)
                }

                SectionHeader {
                    text: qsTr("Library")
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    CompactAction {
                        icon: "library_add"
                        text: qsTr("Add file")
                        disabled: root.busy || root.backend.busy || !Lyrics.trackTitle
                        onTriggered: root.importFile()
                    }

                    CompactAction {
                        icon: "content_paste"
                        text: qsTr("Paste")
                        disabled: root.busy || root.backend.busy || !Lyrics.trackTitle
                        onTriggered: root.pasteLyrics()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    CompactAction {
                        icon: "download"
                        text: qsTr("Save local")
                        disabled: root.busy || root.backend.busy || !Lyrics.selectedCandidate.id
                            || (root.selectedBackend !== "LRCLIB" && root.selectedBackend !== "NetEase")
                        onTriggered: root.saveCurrent()
                    }

                    CompactAction {
                        icon: "folder_open"
                        text: qsTr("Folder")
                        disabled: root.backend.busy
                        onTriggered: root.openLibrary()
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    CompactAction {
                        icon: "closed_caption"
                        text: qsTr("YouTube")
                        disabled: root.busy || root.backend.busy || !Lyrics.trackTitle
                        onTriggered: root.youtubeCaptions()
                    }

                    CompactAction {
                        icon: "refresh"
                        text: qsTr("Refresh")
                        disabled: root.busy || !Lyrics.trackTitle
                        onTriggered: root.refresh()
                    }
                }

                ActionRow {
                    icon: root.sourceOpen ? "expand_less" : "expand_more"
                    text: qsTr("Source")
                    subtext: qsTr("%1 · %2 versions").arg(root.selectedBackend).arg(Lyrics.lyricCandidates.length)
                    onTriggered: root.sourceOpen = !root.sourceOpen
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.sourceOpen
                    spacing: Tokens.spacing.extraSmall

                    StyledText {
                        Layout.fillWidth: true
                        text: Lyrics.loading ? qsTr("Searching…") : !Lyrics.lyricCandidates.length ? qsTr("No versions found") : qsTr("Choose a version")
                        color: Colours.palette.m3outline
                        font: Tokens.font.body.small
                    }

                    Repeater {
                        model: Lyrics.lyricCandidates

                        delegate: StyledRect {
                            id: candidateRow

                            required property var modelData
                            readonly property bool selected: modelData.id === Lyrics.selectedCandidate.id
                                && modelData.backend === Lyrics.selectedCandidate.backend

                            Layout.fillWidth: true
                            implicitWidth: 340
                            implicitHeight: candidateLayout.implicitHeight + Tokens.padding.small * 2
                            color: selected ? Colours.palette.m3secondaryContainer
                                : candidateMouse.containsMouse ? Colours.palette.m3surfaceContainerHigh : "transparent"
                            radius: Tokens.rounding.medium

                            RowLayout {
                                id: candidateLayout

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: Tokens.padding.small
                                anchors.rightMargin: Tokens.padding.small
                                spacing: Tokens.spacing.small

                                MaterialIcon {
                                    text: candidateRow.selected ? "check" : "music_note"
                                    color: candidateRow.selected ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurfaceVariant
                                    fontStyle: Tokens.font.icon.small
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: candidateRow.modelData.title || Lyrics.trackTitle
                                        elide: Text.ElideRight
                                        font: Tokens.font.body.medium
                                    }

                                    StyledText {
                                        Layout.fillWidth: true
                                        text: qsTr("%1 · %2").arg(LyricsBackend.toString(candidateRow.modelData.backend)).arg(candidateRow.modelData.artist || Lyrics.trackArtist)
                                        color: Colours.palette.m3onSurfaceVariant
                                        elide: Text.ElideRight
                                        font: Tokens.font.body.small
                                    }
                                }
                            }

                            MouseArea {
                                id: candidateMouse

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Lyrics.selectedCandidate = candidateRow.modelData;
                                    root.sourceOpen = false;
                                }
                            }
                        }
                    }
                }

                ActionRow {
                    icon: root.timingOpen ? "expand_less" : "expand_more"
                    text: qsTr("Timing")
                    subtext: qsTr("%1 ms offset").arg(Math.round(Lyrics.offset * 1000))
                    onTriggered: root.timingOpen = !root.timingOpen
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: root.timingOpen
                    spacing: Tokens.spacing.extraSmall

                    TextButton {
                        Layout.fillWidth: true
                        text: qsTr("−250")
                        type: TextButton.Tonal
                        onClicked: Lyrics.offset = Math.round((Lyrics.offset - 0.25) * 1000) / 1000
                    }

                    TextButton {
                        Layout.fillWidth: true
                        text: qsTr("Reset")
                        type: TextButton.Tonal
                        onClicked: Lyrics.offset = 0
                    }

                    TextButton {
                        Layout.fillWidth: true
                        text: qsTr("+250")
                        type: TextButton.Tonal
                        onClicked: Lyrics.offset = Math.round((Lyrics.offset + 0.25) * 1000) / 1000
                    }
                }
            }
        }

    }

    Behavior on opacity {
        Anim {
            type: Anim.FastEffects
        }
    }

    Behavior on scale {
        Anim {
            type: Anim.FastSpatial
        }
    }

    component ActionRow: StyledRect {
        id: action

        property alias icon: actionIcon.text
        property alias text: actionText.text
        property alias subtext: actionSubtext.text
        property bool disabled
        signal triggered

        Layout.fillWidth: true
        implicitWidth: 340
        implicitHeight: actionLayout.implicitHeight + Tokens.padding.small * 2
        color: disabled ? "transparent" : actionMouse.containsMouse ? Colours.palette.m3surfaceContainerHigh : "transparent"
        radius: Tokens.rounding.medium
        opacity: disabled ? 0.45 : 1

        RowLayout {
            id: actionLayout

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Tokens.padding.small
            anchors.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.medium

            MaterialIcon {
                id: actionIcon

                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.small
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    id: actionText

                    Layout.fillWidth: true
                    font: Tokens.font.body.medium
                }

                StyledText {
                    id: actionSubtext

                    Layout.fillWidth: true
                    color: Colours.palette.m3onSurfaceVariant
                    elide: Text.ElideMiddle
                    font: Tokens.font.body.small
                }
            }
        }

        MouseArea {
            id: actionMouse

            anchors.fill: parent
            enabled: !action.disabled
            hoverEnabled: true
            cursorShape: action.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: action.triggered()
        }
    }

    component CompactAction: StyledRect {
        id: compactAction

        property alias icon: compactIcon.text
        property alias text: compactText.text
        property bool disabled
        signal triggered

        Layout.fillWidth: true
        implicitHeight: compactLayout.implicitHeight + Tokens.padding.small * 2
        color: disabled ? "transparent" : compactMouse.containsMouse ? Colours.palette.m3surfaceContainerHigh : "transparent"
        radius: Tokens.rounding.medium
        opacity: disabled ? 0.45 : 1

        RowLayout {
            id: compactLayout

            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.small
            anchors.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.small

            MaterialIcon {
                id: compactIcon

                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.small
            }

            StyledText {
                id: compactText

                Layout.fillWidth: true
                elide: Text.ElideRight
                font: Tokens.font.body.small
            }
        }

        MouseArea {
            id: compactMouse

            anchors.fill: parent
            enabled: !compactAction.disabled
            hoverEnabled: true
            cursorShape: compactAction.disabled ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: compactAction.triggered()
        }
    }

    Connections {
        target: root.backend
        function onOperationFinished(): void {
            const result = root.backend.lastResult ?? ({});
            if (result.module === "media" && String(result.action ?? "").startsWith("library_")
                    && result.ok === true && result.action !== "library_open")
                Qt.callLater(() => Lyrics.refresh());
        }
    }
}
