pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import QtQuick.Layouts
import Caelestia.Components
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.components.images
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Media"

    property bool advancedExpanded
    property bool linkEntryOpen
    property bool manualUrlSet
    readonly property bool audioSelected: backend.formValue("downloads", "type", "video") === "audio"
    readonly property var mediaData: backend.moduleData("media")
    readonly property string currentUrl: backend.formValue("downloads", "url")
    readonly property string downloadUrl: currentUrl.length ? currentUrl : activeMediaUrl
    readonly property var activePlayer: Players.active
    readonly property string activeMediaUrl: activePlayer ? String(activePlayer.metadata["xesam:url"] ?? "") : ""
    readonly property string activeArtUrl: Players.getArtUrl(activePlayer)
    readonly property string activeTitle: activePlayer ? String(activePlayer.trackTitle ?? "") : ""
    readonly property string probedThumbnail: backend.downloadProbeUrl === currentUrl ? String(backend.downloadProbeData.thumbnail ?? "") : ""
    readonly property string thumbnailSource: activeArtUrl.length ? activeArtUrl : probedThumbnail.length ? probedThumbnail : youtubeThumbnail(currentUrl)
    readonly property string mediaTitle: activeTitle.length ? activeTitle : backend.downloadProbeUrl === currentUrl ? String(backend.downloadProbeData.title ?? "") : ""
    readonly property string mediaChannel: backend.downloadProbeUrl === currentUrl ? String(backend.downloadProbeData.channel ?? "") : ""
    readonly property bool downloadRunning: backend.busy && backend.operationModule === "downloads"
    readonly property list<MenuItem> videoItems: [
        MenuItem { text: "MP4 · Best"; activeText: "Video"; activeIcon: "movie"; trailingIcon: "check" },
        MenuItem { text: "MP4 · 1080p"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { text: "MP4 · 720p"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { text: "MP4 · 480p"; activeText: "Video"; activeIcon: "movie" }
    ]
    readonly property list<MenuItem> audioItems: [
        MenuItem { text: "M4A · Best available"; activeText: "Audio"; activeIcon: "audio_file"; trailingIcon: "check" },
        MenuItem { text: "MP3 · Best available"; activeText: "Audio"; activeIcon: "audio_file" }
    ]
    readonly property MenuItem activeVideoItem: videoItems.find(item => item.text.endsWith(backend.formValue("downloads", "quality", "Best") === "Best" ? "Best" : backend.formValue("downloads", "quality"))) ?? videoItems[0]
    readonly property MenuItem activeAudioItem: audioItems.find(item => item.text.startsWith(backend.formValue("downloads", "audio_format", "M4A"))) ?? audioItems[0]

    readonly property string selectedSummary: "Video · " + activeVideoItem.text + "   Audio · " + activeAudioItem.text

    function updateMenuChecks(): void {
        for (const item of videoItems)
            item.trailingIcon = item === activeVideoItem ? "check" : "";
        for (const item of audioItems)
            item.trailingIcon = item === activeAudioItem ? "check" : "";
    }

    function syncActiveMedia(): void {
        if (!manualUrlSet && !currentUrl.length && /^https?:\/\/[^\s]+$/.test(activeMediaUrl)) {
            backend.setFormValue("downloads", "url", activeMediaUrl);
            backend.clearDownloadProbe();
            probeTimer.restart();
        }
    }

    function youtubeThumbnail(rawUrl: string): string {
        const patterns = [
            /youtu\.be\/([A-Za-z0-9_-]{6,})/,
            /[?&]v=([A-Za-z0-9_-]{6,})/,
            /youtube\.com\/(?:shorts|embed|live)\/([A-Za-z0-9_-]{6,})/
        ];
        for (const pattern of patterns) {
            const match = rawUrl.match(pattern);
            if (match)
                return "https://i.ytimg.com/vi/" + match[1] + "/hqdefault.jpg";
        }
        return "";
    }

    function downloadMode(): string {
        if (audioSelected)
            return backend.formValue("downloads", "audio_format", "M4A") === "MP3" ? "audio-mp3" : "audio-m4a";
        const quality = backend.formValue("downloads", "quality", "Best");
        if (quality === "1080p")
            return "video-1080";
        if (quality === "720p")
            return "video-720";
        if (quality === "480p")
            return "video-480";
        return "video-best";
    }

    function downloadExtras(): string {
        const saveThumbnail = backend.formValue("downloads", "thumbnail") === "true";
        const subtitles = backend.formValue("downloads", "subs") === "true";
        const cover = backend.formValue("downloads", "cover") === "true";
        if (audioSelected) {
            if (cover && saveThumbnail)
                return "cover-thumbnail";
            if (cover)
                return "cover";
            if (saveThumbnail)
                return "thumbnail";
            return "none";
        }
        if (saveThumbnail && subtitles)
            return "thumbnail-subs";
        if (saveThumbnail)
            return "thumbnail";
        if (subtitles)
            return "subs";
        return "none";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        height: implicitHeight
        spacing: Tokens.spacing.large

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: -Tokens.spacing.large
            text: root.selectedSummary
            horizontalAlignment: Text.AlignRight
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.label.medium
            elide: Text.ElideRight
        }

        StyledClippingRect {
            id: thumbnailWrapper

            Layout.alignment: Qt.AlignHCenter
            implicitHeight: Math.min(320, Math.round(root.cappedWidth * 0.5))
            implicitWidth: Math.min(root.cappedWidth, Math.round(implicitHeight * 16 / 9))
            Layout.minimumHeight: implicitHeight
            Layout.minimumWidth: implicitWidth
            color: Colours.tPalette.m3surfaceContainer
            radius: Tokens.rounding.large

            Loader {
                anchors.centerIn: parent
                active: root.thumbnailSource.length === 0 || thumbnail.status === Image.Error
                visible: active
                sourceComponent: ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    MaterialIcon {
                        Layout.alignment: Qt.AlignHCenter
                        text: "video_library"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: "YouTube thumbnail"
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.body.large
                    }
                }
            }

            FadeImage {
                id: thumbnail

                anchors.fill: parent
                source: root.thumbnailSource
                fadeOutAnim: Anim.DefaultEffects
                fadeInAnim: Anim.SlowEffects
            }

            SplitButton {
                id: videoSelector

                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: Tokens.padding.medium
                type: SplitButton.Tonal
                fallbackIcon: "movie"
                fallbackText: "Video"
                menuItems: root.videoItems
                active: root.activeVideoItem
                colour: root.audioSelected ? Colours.palette.m3surfaceContainer : Colours.palette.m3primary
                textColour: root.audioSelected ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3onPrimary
                disabled: root.downloadRunning
                // The left half is the type toggle; the arrow still opens
                // the format/quality menu.
                stateLayer.onClicked: {
                    root.backend.setFormValue("downloads", "type", "video");
                    root.updateMenuChecks();
                }
                menu.onItemSelected: item => {
                    const value = item.text.split(" · ")[1];
                    root.backend.setFormValue("downloads", "type", "video");
                    root.backend.setFormValue("downloads", "quality", value === "Best" ? "Best" : value);
                    root.updateMenuChecks();
                }
            }

            StyledSwitch {
                id: videoModeSwitch

                anchors.left: videoSelector.right
                anchors.leftMargin: Tokens.spacing.extraSmall
                anchors.verticalCenter: videoSelector.verticalCenter
                checked: !root.audioSelected
                enabled: !root.downloadRunning
                onToggled: root.backend.setFormValue("downloads", "type", "video")
            }

            SplitButton {
                id: audioSelector

                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: Tokens.padding.medium
                type: SplitButton.Tonal
                fallbackIcon: "audio_file"
                fallbackText: "Audio"
                menuItems: root.audioItems
                active: root.activeAudioItem
                colour: root.audioSelected ? Colours.palette.m3primary : Colours.palette.m3surfaceContainer
                textColour: root.audioSelected ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                disabled: root.downloadRunning
                stateLayer.onClicked: {
                    root.backend.setFormValue("downloads", "type", "audio");
                    root.updateMenuChecks();
                }
                menu.onItemSelected: item => {
                    root.backend.setFormValue("downloads", "type", "audio");
                    root.backend.setFormValue("downloads", "audio_format", item.text.split(" · ")[0]);
                    root.updateMenuChecks();
                }
            }

            StyledSwitch {
                id: audioModeSwitch

                anchors.right: audioSelector.left
                anchors.rightMargin: Tokens.spacing.extraSmall
                anchors.verticalCenter: audioSelector.verticalCenter
                checked: root.audioSelected
                enabled: !root.downloadRunning
                onToggled: root.backend.setFormValue("downloads", "type", "audio")
            }

            IconButton {
                id: linkButton

                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.padding.medium
                icon: "link"
                type: IconButton.Tonal
                isRound: true
                disabled: root.downloadRunning
                onClicked: {
                    root.linkEntryOpen = !root.linkEntryOpen;
                    if (root.linkEntryOpen && !mediaUrl.text.length) {
                        mediaUrl.text = root.currentUrl || root.activeMediaUrl;
                        if (!root.currentUrl.length && /^https?:\/\/[^\s]+$/.test(root.activeMediaUrl))
                            root.backend.setFormValue("downloads", "url", root.activeMediaUrl);
                    }
                }
            }

            StyledTextField {
                id: mediaUrl

                anchors.left: parent.left
                anchors.right: linkButton.left
                anchors.bottom: parent.bottom
                anchors.leftMargin: Tokens.padding.medium
                anchors.rightMargin: Tokens.padding.small
                anchors.bottomMargin: Tokens.padding.medium
                visible: root.linkEntryOpen
                text: root.currentUrl
                placeholderText: "Paste a YouTube URL"
                leadingIcon: "link"
                enabled: !root.downloadRunning
                z: 10
                onTextEdited: {
                    root.manualUrlSet = true;
                    root.backend.setFormValue("downloads", "url", text);
                    root.backend.clearDownloadProbe();
                    probeTimer.restart();
                }
            }

            // Keep advanced options in the same visual control strip as the
            // media selectors and link action. The panel itself opens upward
            // so it never adds a separate page row.
            Item {
                id: advancedDock

                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.padding.medium
                implicitWidth: advancedButton.implicitWidth
                implicitHeight: advancedButton.implicitHeight
                z: root.advancedExpanded ? 20 : 6

                SplitButton {
                    id: advancedButton

                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    type: SplitButton.Tonal
                    fallbackIcon: "tune"
                    fallbackText: "Advanced"
                    menuItems: []
                    expanded: root.advancedExpanded
                    menuOnTop: true
                    stateLayer.onClicked: root.advancedExpanded = !root.advancedExpanded
                    onExpandedChanged: {
                        if (expanded !== root.advancedExpanded)
                            root.advancedExpanded = expanded;
                    }
                }

                StyledRect {
                    id: advancedPanel

                    anchors.left: advancedButton.left
                    anchors.bottom: advancedButton.top
                    width: Math.min(root.cappedWidth, 430)
                    implicitHeight: advancedRows.implicitHeight + Tokens.padding.small * 2
                    visible: root.advancedExpanded
                    color: Colours.tPalette.m3surfaceContainerHigh
                    radius: Tokens.rounding.large
                    border.width: 1
                    border.color: Colours.palette.m3outlineVariant

                    ColumnLayout {
                        id: advancedRows

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.small
                        spacing: Tokens.spacing.extraSmall / 2

                        ToggleRow {
                            first: true
                            text: "Thumbnail"
                            subtext: "Save a copy beside the downloaded media"
                            checked: root.backend.formValue("downloads", "thumbnail") === "true"
                            enabled: !root.downloadRunning
                            onToggled: root.backend.setFormValue("downloads", "thumbnail", checked ? "true" : "false")
                        }

                        ToggleRow {
                            text: "Lyrics"
                            subtext: "Show the floating lyrics overlay"
                            checked: root.mediaData.floating_visible === true
                            enabled: !root.backend.busy
                            onToggled: root.backend.runAction("media", checked ? "show" : "hide", {})
                        }

                        ToggleRow {
                            visible: !root.audioSelected
                            last: !root.audioSelected
                            text: "Subtitles"
                            subtext: "Download and embed captions when available"
                            checked: root.backend.formValue("downloads", "subs") === "true"
                            enabled: !root.downloadRunning
                            onToggled: root.backend.setFormValue("downloads", "subs", checked ? "true" : "false")
                        }

                        ToggleRow {
                            visible: root.audioSelected
                            last: root.audioSelected
                            text: "Cover art"
                            subtext: "Embed the video thumbnail in the audio file"
                            checked: root.backend.formValue("downloads", "cover") === "true"
                            enabled: !root.downloadRunning
                            onToggled: root.backend.setFormValue("downloads", "cover", checked ? "true" : "false")
                        }
                    }
                }
            }

            Loader {
                anchors.centerIn: parent
                active: root.backend.downloadProbeBusy
                visible: active
                sourceComponent: LoadingIndicator {
                    containsIcon: true
                    implicitSize: Math.min(thumbnailWrapper.width, thumbnailWrapper.height) * 0.25
                }
            }

            Item {
                id: progressFrame

                anchors.fill: parent
                z: 5
                visible: root.downloadRunning
                property real indeterminateProgress: 0.08
                readonly property real progress: root.backend.operationProgressReliable && root.backend.operationProgress >= 0
                    ? Math.max(0, Math.min(1, root.backend.operationProgress / 100))
                    : indeterminateProgress
                readonly property real perimeter: width * 2 + height * 2
                readonly property real distance: perimeter * progress
                readonly property real lineWidth: Math.max(4, Tokens.padding.extraSmall)

                SequentialAnimation on indeterminateProgress {
                    running: progressFrame.visible && !root.backend.operationProgressReliable
                    loops: Animation.Infinite
                    NumberAnimation {
                        from: 0.08
                        to: 1
                        duration: 1400
                        easing.type: Easing.InOutCubic
                    }
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    width: Math.min(parent.width, progressFrame.distance)
                    height: progressFrame.lineWidth
                    color: Colours.palette.m3primary
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: progressFrame.lineWidth
                    height: Math.min(parent.height, Math.max(0, progressFrame.distance - parent.width))
                    color: Colours.palette.m3primary
                }

                Rectangle {
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    width: Math.min(parent.width, Math.max(0, progressFrame.distance - parent.width - parent.height))
                    height: progressFrame.lineWidth
                    color: Colours.palette.m3primary
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    width: progressFrame.lineWidth
                    height: Math.min(parent.height, Math.max(0, progressFrame.distance - parent.width * 2 - parent.height))
                    color: Colours.palette.m3primary
                }
            }
        }

        ColumnLayout {
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: thumbnailWrapper.implicitWidth
            visible: root.mediaTitle.length > 0 || root.backend.downloadProbeError.length > 0
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                visible: root.mediaTitle.length > 0
                text: root.mediaTitle
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3onSurface
                font: Tokens.font.body.large
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.mediaChannel.length > 0
                text: root.mediaChannel
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.backend.downloadProbeError.length > 0
                text: root.backend.downloadProbeError
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3error
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        RowLayout {
            Layout.fillWidth: true

            StyledTextField {
                id: mediaOutput

                Layout.fillWidth: true
                text: root.backend.formValue("downloads", "output")
                placeholderText: "Save folder · default ~/Downloads"
                leadingIcon: "folder"
                enabled: !root.downloadRunning
                onTextEdited: root.backend.setFormValue("downloads", "output", text)
            }

            TextButton {
                text: "Choose folder"
                type: TextButton.Tonal
                enabled: !root.downloadRunning
                onClicked: mediaPicker.open()
            }

            IconButton {
                icon: "download"
                type: IconButton.Filled
                isRound: true
                disabled: (!(root.downloadUrl.length || root.activeTitle.length) || root.backend.busy)
                onClicked: root.backend.runTask("downloads", "download", {
                    url: root.downloadUrl,
                    title: root.activeTitle,
                    output: mediaOutput.text,
                    mode: root.downloadMode(),
                    extras: root.downloadExtras()
                })
            }
        }

        OutputCard {
            backend: root.backend
            moduleName: "media"
        }

        Timer {
            id: probeTimer

            interval: 650
            repeat: false
            onTriggered: root.backend.probeDownload(root.currentUrl)
        }

        FolderDialog {
            id: mediaPicker

            title: "Select save folder"
            onAccepted: {
                mediaOutput.text = decodeURIComponent(selectedFolder.toString().replace("file://", ""));
                root.backend.setFormValue("downloads", "output", mediaOutput.text);
            }
        }

        Connections {
            target: root.activePlayer
            function onPostTrackChanged(): void { root.syncActiveMedia(); }
            function onTrackTitleChanged(): void { root.syncActiveMedia(); }
        }

        Connections {
            target: root.backend
            function onFormStateChanged(): void { root.updateMenuChecks(); }
        }
    }

    Component.onCompleted: {
        backend.refreshStatus("media");
        syncActiveMedia();
        if (/^https?:\/\/[^\s]+$/.test(currentUrl))
            probeTimer.restart();
        updateMenuChecks();
    }

}
