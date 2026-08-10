pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.services
import qs.modules.yesko
import qs.modules.yesko.components

StyledRect {
    id: root

    required property var backend
    required property var mediaData
    property bool expanded

    Layout.fillWidth: true
    color: Colours.tPalette.m3surfaceContainer
    radius: Tokens.rounding.large
    implicitHeight: body.implicitHeight + Tokens.padding.medium * 2

    readonly property bool hasTrack: Boolean(Lyrics.trackTitle || Lyrics.trackArtist)
    readonly property bool hasCandidate: Boolean(Lyrics.selectedCandidate?.id)
    readonly property bool busy: root.backend.busy && root.backend.operationModule === "media"
    readonly property string trackText: root.hasTrack
        ? (Lyrics.trackArtist || "Unknown artist") + " — " + (Lyrics.trackTitle || "Unknown title")
        : "No active track"

    function run(action, values) {
        values = values ?? ({});
        if (!root.backend.busy)
            root.backend.runAction("media", action, values);
    }

    function trackParams(): var {
        return { artist: Lyrics.trackArtist || "Unknown Artist", title: Lyrics.trackTitle || "Unknown Title" };
    }

    function restoreWindow(): void {
        if (root.mediaData.floating_visible === true)
            LyricsWindowFactory.open(root.backend);
    }

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: "lyrics"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.medium
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    text: "Lyrics"
                    font: Tokens.font.body.medium
                }

                StyledText {
                    Layout.fillWidth: true
                    text: root.trackText
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                    elide: Text.ElideRight
                }
            }

            TextButton {
                text: root.expanded ? "Hide" : "Manage"
                type: TextButton.Tonal
                activeFocusOnTab: true
                Accessible.name: root.expanded ? "Hide lyrics controls" : "Manage lyrics"
                onClicked: root.expanded = !root.expanded
            }
        }

        StableToggleRow {
            text: "Floating lyrics"
            subtext: root.mediaData.floating_visible === true ? "Visible" : "Hidden"
            checked: root.mediaData.floating_visible === true
            enabled: !root.backend.busy
            onToggled: next => root.run(next ? "show" : "hide")
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.expanded
            spacing: Tokens.spacing.extraSmall

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                TextButton {
                    text: "Add file"
                    type: TextButton.Tonal
                    enabled: root.hasTrack && !root.backend.busy
                    onClicked: root.run("library_import", root.trackParams())
                }
                TextButton {
                    text: "Paste"
                    type: TextButton.Tonal
                    enabled: root.hasTrack && !root.backend.busy
                    onClicked: root.run("library_paste", root.trackParams())
                }
                TextButton {
                    text: "YouTube"
                    type: TextButton.Tonal
                    enabled: root.hasTrack && !root.backend.busy
                    onClicked: root.run("library_youtube", root.trackParams())
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                TextButton {
                    text: "Save local"
                    type: TextButton.Tonal
                    enabled: root.hasCandidate && !root.backend.busy
                    onClicked: root.run("library_save", {
                        backend: LyricsBackend.toString(Lyrics.selectedCandidate.backend),
                        candidate_id: Lyrics.selectedCandidate.id,
                        artist: Lyrics.trackArtist || "Unknown Artist",
                        title: Lyrics.trackTitle || "Unknown Title"
                    })
                }
                TextButton {
                    text: "Folder"
                    type: TextButton.Tonal
                    enabled: !root.backend.busy
                    onClicked: root.run("library_open")
                }
                TextButton {
                    text: "Refresh"
                    type: TextButton.Tonal
                    enabled: root.hasTrack && !root.backend.busy
                    onClicked: { Lyrics.refresh(); root.backend.refreshStatus("media"); }
                }
            }

            StableToggleRow {
                text: "Transparent background"
                subtext: root.mediaData.transparent_background === true ? "On" : "Off"
                checked: root.mediaData.transparent_background === true
                enabled: !root.backend.busy
                onToggled: next => root.run(next ? "background_on" : "background_off")
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                TextButton {
                    text: "−250 ms"
                    type: TextButton.Text
                    enabled: root.hasTrack && !root.backend.busy
                    onClicked: Lyrics.offset = Number(Lyrics.offset) - 250
                }
                StyledText {
                    Layout.fillWidth: true
                    text: "Offset: " + Number(Lyrics.offset || 0) + " ms"
                    horizontalAlignment: Text.AlignHCenter
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                }
                TextButton {
                    text: "+250 ms"
                    type: TextButton.Text
                    enabled: root.hasTrack && !root.backend.busy
                    onClicked: Lyrics.offset = Number(Lyrics.offset) + 250
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.hasTrack && Lyrics.lyricCandidates.length > 0
                spacing: Tokens.spacing.extraSmall

                StyledText {
                    text: "Source versions"
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                }

                ListView {
                    Layout.fillWidth: true
                    implicitHeight: Math.min(140, contentHeight)
                    clip: true
                    model: Lyrics.lyricCandidates
                    reuseItems: true
                    delegate: TextButton {
                        required property var modelData
                        width: ListView.view.width
                        text: modelData.title || modelData.backend || "Lyrics version"
                        type: modelData.id === Lyrics.selectedCandidate.id ? TextButton.Tonal : TextButton.Text
                        enabled: !root.backend.busy
                        onClicked: Lyrics.selectedCandidate = modelData
                    }
                }
            }
        }
    }

    Connections {
        target: root.backend

        function onOperationFinished(): void {
            const result = root.backend.lastResult ?? {};
            if (result.module !== "media")
                return;
            root.backend.refreshStatus("media");
            if (result.ok === true && result.action === "show")
                LyricsWindowFactory.open(root.backend);
            else if (result.ok === true && result.action === "hide")
                LyricsWindowFactory.close();
            else if (result.ok === true && String(result.action).startsWith("library_"))
                Lyrics.refresh();
        }

        function onStatusDataChanged(): void {
            if (root.backend.statusModule === "media")
                Qt.callLater(() => root.restoreWindow());
        }
    }

    Component.onCompleted: root.restoreWindow()
}
