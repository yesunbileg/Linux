pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Dialogs
import QtQuick.Controls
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

    function pageActivated(): void { backend.refreshStatus("media"); }

    property bool advancedExpanded
    property bool linkEntryOpen
    property bool manualUrlSet
    property var savedFolders: backend.savedDownloadFolders()
    property int selectedFolderIndex: -1
    readonly property bool videoFormatsEnabled: selectedVideoModes.length > 0
    readonly property bool audioFormatsEnabled: selectedAudioModes.length > 0
    readonly property bool audioSelected: selectedAudioModes.length > 0 && selectedVideoModes.length === 0
    readonly property var selectedVideoModes: selectedModes("video_formats", "video-best")
    readonly property var selectedAudioModes: selectedModes("audio_formats", "audio-m4a")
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
        MenuItem { property string formatKey: "video-best"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · Best"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { property string formatKey: "video-1080"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · 1080p"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { property string formatKey: "video-720"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · 720p"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { property string formatKey: "video-480"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · 480p"; activeText: "Video"; activeIcon: "movie" }
    ]
    readonly property list<MenuItem> audioItems: [
        MenuItem { property string formatKey: "audio-m4a"; property bool showSwitch: true; property bool switchChecked: root.selectedAudioModes.indexOf(formatKey) >= 0; text: "M4A · Best available"; activeText: "Audio"; activeIcon: "audio_file" },
        MenuItem { property string formatKey: "audio-mp3"; property bool showSwitch: true; property bool switchChecked: root.selectedAudioModes.indexOf(formatKey) >= 0; text: "MP3 · Best available"; activeText: "Audio"; activeIcon: "audio_file" }
    ]
    readonly property MenuItem activeVideoItem: videoItems.find(item => selectedVideoModes.indexOf(item.formatKey) >= 0) ?? videoItems[0]
    readonly property MenuItem activeAudioItem: audioItems.find(item => selectedAudioModes.indexOf(item.formatKey) >= 0) ?? audioItems[0]

    readonly property string selectedSummary: selectedLabels().join("  ·  ") || "No formats selected"

    function selectedModes(key: string, fallback: string): var {
        const raw = backend.formValue("downloads", key, fallback);
        if (!raw.trim().length)
            return [];
        const values = raw.split(",").map(value => value.trim()).filter(value => value.length > 0);
        return values;
    }

    function toggleMode(key: string, mode: string): void {
        const values = selectedModes(key, mode);
        const index = values.indexOf(mode);
        if (index >= 0)
            values.splice(index, 1);
        else
            values.push(mode);
        backend.setFormValue("downloads", key, values.join(","));
        backend.setFormValue("downloads", "type", selectedVideoModes.length ? "video" : "audio");
        updateMenuChecks();
    }

    function selectedLabels(): var {
        return selectedVideoModes.concat(selectedAudioModes).map(mode => {
            const item = videoItems.concat(audioItems).find(candidate => candidate.formatKey === mode);
            return item ? item.text : mode;
        });
    }

    function updateMenuChecks(): void {
        for (const item of videoItems)
            item.trailingIcon = selectedVideoModes.indexOf(item.formatKey) >= 0 ? "toggle_on" : "toggle_off";
        for (const item of audioItems)
            item.trailingIcon = selectedAudioModes.indexOf(item.formatKey) >= 0 ? "toggle_on" : "toggle_off";
    }

    function syncActiveMedia(): void {
        if (!manualUrlSet && !currentUrl.length && /^https?:\/\/[^\s]+$/.test(activeMediaUrl)) {
            backend.setFormValue("downloads", "url", activeMediaUrl);
            backend.clearDownloadProbe();
            probeTimer.restart();
        }
    }

    function syncFolderSelection(): void {
        selectedFolderIndex = savedFolders.indexOf(mediaOutput.text);
    }

    function saveCurrentFolder(): void {
        backend.saveDownloadFolder(mediaOutput.text);
        savedFolders = backend.savedDownloadFolders();
        syncFolderSelection();
    }

    function removeCurrentFolder(): void {
        if (selectedFolderIndex < 0 || savedFolders.length <= 1)
            return;
        backend.removeDownloadFolder(savedFolders[selectedFolderIndex]);
        savedFolders = backend.savedDownloadFolders();
        mediaOutput.text = savedFolders[0] ?? "~/Downloads";
        backend.setFormValue("downloads", "output", mediaOutput.text);
        syncFolderSelection();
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

    function downloadModes(): string { return selectedVideoModes.concat(selectedAudioModes).join(","); }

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

    function downloadExtrasByMode(): string {
        const saveThumbnail = backend.formValue("downloads", "thumbnail") === "true";
        const subtitles = backend.formValue("downloads", "subs") === "true";
        const cover = backend.formValue("downloads", "cover") === "true";
        const videoExtras = saveThumbnail && subtitles ? "thumbnail-subs" : saveThumbnail ? "thumbnail" : subtitles ? "subs" : "none";
        const audioExtras = cover && saveThumbnail ? "cover-thumbnail" : cover ? "cover" : saveThumbnail ? "thumbnail" : "none";
        const result = {};
        for (const mode of selectedVideoModes)
            result[mode] = videoExtras;
        for (const mode of selectedAudioModes)
            result[mode] = audioExtras;
        return JSON.stringify(result);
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
                colour: root.videoFormatsEnabled ? Colours.palette.m3primary : Colours.palette.m3surfaceContainer
                textColour: root.videoFormatsEnabled ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                disabled: root.downloadRunning
                // The left half is the type toggle; the arrow still opens
                // the format/quality menu.
                stateLayer.onClicked: {
                    root.backend.setFormValue("downloads", "type", "video");
                    root.updateMenuChecks();
                }
                menu.onItemSelected: item => root.toggleMode("video_formats", item.formatKey)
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
                colour: root.audioFormatsEnabled ? Colours.palette.m3primary : Colours.palette.m3surfaceContainer
                textColour: root.audioFormatsEnabled ? Colours.palette.m3onPrimary : Colours.palette.m3onSurfaceVariant
                disabled: root.downloadRunning
                stateLayer.onClicked: {
                    root.backend.setFormValue("downloads", "type", "audio");
                    root.updateMenuChecks();
                }
                menu.onItemSelected: item => root.toggleMode("audio_formats", item.formatKey)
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
                    width: Math.min(root.cappedWidth, 360)
                    implicitHeight: advancedRows.implicitHeight + Tokens.padding.small * 2
                    visible: root.advancedExpanded
                    color: Colours.palette.m3surfaceContainerLow
                    radius: Tokens.rounding.large
                    border.width: 0

                    ColumnLayout {
                        id: advancedRows

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.small
                        spacing: Tokens.spacing.extraSmall / 2

                        StableToggleRow {
                            first: true
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            text: "Thumbnail"
                            subtext: "Save a copy beside the downloaded media"
                            checked: root.backend.formValue("downloads", "thumbnail") === "true"
                            enabled: !root.downloadRunning
                            onToggled: nextChecked => root.backend.setFormValue("downloads", "thumbnail", nextChecked ? "true" : "false")
                        }

                        StableToggleRow {
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            text: "Lyrics"
                            subtext: "Show the floating lyrics overlay"
                            checked: root.mediaData.floating_visible === true
                            enabled: !root.backend.busy
                            onToggled: nextChecked => root.backend.runAction("media", nextChecked ? "show" : "hide", {})
                        }

                        StableToggleRow {
                            visible: root.videoFormatsEnabled
                            last: !root.audioFormatsEnabled
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            text: "Subtitles"
                            subtext: "Download and embed captions when available"
                            checked: root.backend.formValue("downloads", "subs") === "true"
                            enabled: !root.downloadRunning
                            onToggled: nextChecked => root.backend.setFormValue("downloads", "subs", nextChecked ? "true" : "false")
                        }

                        StableToggleRow {
                            visible: root.audioFormatsEnabled
                            last: true
                            horizontalPadding: Tokens.padding.medium
                            verticalPadding: Tokens.padding.small
                            text: "Cover art"
                            subtext: "Embed the video thumbnail in the audio file"
                            checked: root.backend.formValue("downloads", "cover") === "true"
                            enabled: !root.downloadRunning
                            onToggled: nextChecked => root.backend.setFormValue("downloads", "cover", nextChecked ? "true" : "false")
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
                onTextEdited: {
                    root.backend.setFormValue("downloads", "output", text);
                    root.selectedFolderIndex = -1;
                }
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
                disabled: (!(root.downloadUrl.length || root.activeTitle.length) || root.downloadModes().length === 0 || root.backend.busy)
                onClicked: root.backend.runTask("downloads", "download", {
                    url: root.downloadUrl,
                    title: root.activeTitle,
                    output: mediaOutput.text,
                    modes: root.downloadModes(),
                    extras: root.downloadExtras(),
                    extras_by_mode: root.downloadExtrasByMode()
                })
            }
        }

        RowLayout {
            Layout.fillWidth: true

            ComboBox {
                id: folderSelector
                Layout.fillWidth: true
                model: root.savedFolders
                currentIndex: root.selectedFolderIndex
                enabled: !root.downloadRunning
                onActivated: {
                    mediaOutput.text = model[currentIndex];
                    root.backend.setFormValue("downloads", "output", mediaOutput.text);
                    root.selectedFolderIndex = currentIndex;
                }
            }

            TextButton {
                text: "Save location"
                type: TextButton.Tonal
                enabled: !root.downloadRunning && mediaOutput.text.trim().length > 0
                onClicked: root.saveCurrentFolder()
            }

            TextButton {
                text: "Remove"
                type: TextButton.Text
                enabled: !root.downloadRunning && root.selectedFolderIndex >= 0 && root.savedFolders.length > 1
                onClicked: root.removeCurrentFolder()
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
                root.selectedFolderIndex = -1;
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
            function onDownloadFoldersChanged(): void {
                root.savedFolders = root.backend.savedDownloadFolders();
                root.syncFolderSelection();
            }
        }
    }

    Component.onCompleted: {
        pageActivated();
        savedFolders = backend.savedDownloadFolders();
        syncActiveMedia();
        if (/^https?:\/\/[^\s]+$/.test(currentUrl))
            probeTimer.restart();
        updateMenuChecks();
        syncFolderSelection();
    }

}
