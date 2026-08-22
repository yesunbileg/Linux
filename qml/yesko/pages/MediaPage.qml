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
    property bool locationSaved
    property var savedFolders: backend.savedDownloadFolders()
    property int selectedFolderIndex: -1
    readonly property bool videoFormatsEnabled: selectedVideoModes.length > 0
    readonly property bool audioFormatsEnabled: selectedAudioModes.length > 0
    readonly property bool audioSelected: selectedAudioModes.length > 0 && selectedVideoModes.length === 0
    readonly property var selectedVideoModes: selectedModes("video_formats", "video-best")
    readonly property var selectedAudioModes: selectedModes("audio_formats", "audio-m4a")
    readonly property var mediaData: backend.moduleData("media")
    readonly property string currentUrl: backend.formValue("downloads", "url")
    // Super + Y needs a playable track, not Caelestia's globally selected
    // output device. A Bluetooth receiver can register as MPRIS but has no
    // title/artist/length, so prefer any real track only on this page.
    readonly property var activePlayer: Players.list.find(player => player
        && String(player.trackTitle ?? "").trim().length
        && String(player.trackArtist ?? "").trim().length
        && Number(player.length ?? 0) > 0) ?? Players.active
    readonly property string activeMediaUrl: activePlayer ? String(activePlayer.metadata["xesam:url"] ?? "") : ""
    // Keep the original MPRIS art URL separate from the display source.  Some
    // image components rewrite their source after loading, but this is the
    // URL that may still contain YouTube's video ID.
    readonly property string activeTrackArtUrl: activePlayer ? String(activePlayer.trackArtUrl ?? "") : ""
    readonly property string activeArtUrl: Players.getArtUrl(activePlayer)
    readonly property string activeTitle: activePlayer ? String(activePlayer.trackTitle ?? "") : ""
    readonly property string activeArtist: activePlayer ? String(activePlayer.trackArtist ?? "") : ""
    // Some MPRIS players expose title/artist as convenience properties but
    // leave `length` at zero. Read the original metadata length first.
    readonly property int activeDurationMs: activePlayer ? Math.round(Number(activePlayer.metadata["mpris:length"] ?? activePlayer.length ?? 0) / 1000) : 0
    property string nowPlayingResolveKey: ""
    property string autoResolvedVideoUrl: ""
    property int initialMediaSyncAttempts: 0
    // Keep the resolved URL reactive. The download buttons must become ready
    // the moment the resolver returns, even before the optional form/probe
    // update finishes.
    readonly property string resolvedNowPlayingUrl: {
        const detail = backend.nowPlayingResolveData;
        if (detail.resolved !== true
                || String(detail.title ?? "") !== activeTitle
                || String(detail.artist ?? "") !== activeArtist
                || Number(detail.duration_ms ?? 0) !== activeDurationMs)
            return "";
        const url = String(detail.url ?? "");
        return /^https?:\/\/[^\s]+$/.test(url) ? url : "";
    }
    readonly property string probedThumbnail: backend.downloadProbeUrl === currentUrl ? String(backend.downloadProbeData.thumbnail ?? "") : ""
    // This is the thumbnail belonging to the selected download URL. MPRIS art
    // is only a temporary fallback while that URL is still being resolved.
    readonly property string resolvedThumbnailUrl: resolvedNowPlayingUrl.length ? resolvedNowPlayingUrl : autoResolvedVideoUrl.length ? autoResolvedVideoUrl : currentUrl
    readonly property string thumbnailSource: probedThumbnail.length ? probedThumbnail : youtubeThumbnail(resolvedThumbnailUrl).length ? youtubeThumbnail(resolvedThumbnailUrl) : activeArtUrl
    readonly property string thumbnailVideoUrl: youtubeVideoUrl(activeTrackArtUrl) || youtubeVideoUrl(thumbnailSource)
    // A manual link always wins. Otherwise a YouTube thumbnail selects its
    // own video automatically, so Download never needs a pasted URL.
    readonly property string directVideoUrl: {
        if (manualUrlSet && /^https?:\/\/[^\s]+$/.test(currentUrl))
            return currentUrl;
        if (resolvedNowPlayingUrl.length)
            return resolvedNowPlayingUrl;
        if (autoResolvedVideoUrl.length)
            return autoResolvedVideoUrl;
        if (thumbnailVideoUrl.length)
            return thumbnailVideoUrl;
        if (/^https?:\/\/[^\s]+$/.test(activeMediaUrl))
            return activeMediaUrl;
        return /^https?:\/\/[^\s]+$/.test(currentUrl) ? currentUrl : "";
    }
    readonly property string mediaTitle: activeTitle.length ? activeTitle : backend.downloadProbeUrl === currentUrl ? String(backend.downloadProbeData.title ?? "") : ""
    readonly property string mediaChannel: backend.downloadProbeUrl === currentUrl ? String(backend.downloadProbeData.channel ?? "") : ""
    readonly property bool downloadRunning: backend.busy && backend.operationModule === "downloads"
    readonly property bool hasDownloadTarget: directVideoUrl.length > 0
    readonly property list<MenuItem> videoItems: [
        MenuItem { property string formatKey: "video-best"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · Best"; icon: "movie"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { property string formatKey: "video-1080"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · 1080p"; icon: "high_quality"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { property string formatKey: "video-720"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · 720p"; icon: "video_settings"; activeText: "Video"; activeIcon: "movie" },
        MenuItem { property string formatKey: "video-480"; property bool showSwitch: true; property bool switchChecked: root.selectedVideoModes.indexOf(formatKey) >= 0; text: "MP4 · 480p"; icon: "video_file"; activeText: "Video"; activeIcon: "movie" }
    ]
    readonly property list<MenuItem> audioItems: [
        MenuItem { property string formatKey: "audio-opus"; property bool showSwitch: true; property bool switchChecked: root.selectedAudioModes.indexOf(formatKey) >= 0; text: "Original Opus · Best audio"; icon: "high_quality"; activeText: "Audio"; activeIcon: "audio_file" },
        MenuItem { property string formatKey: "audio-m4a"; property bool showSwitch: true; property bool switchChecked: root.selectedAudioModes.indexOf(formatKey) >= 0; text: "M4A · Best available"; icon: "audio_file"; activeText: "Audio"; activeIcon: "audio_file" },
        MenuItem { property string formatKey: "audio-mp3"; property bool showSwitch: true; property bool switchChecked: root.selectedAudioModes.indexOf(formatKey) >= 0; text: "MP3 · Best available"; icon: "music_note"; activeText: "Audio"; activeIcon: "audio_file" }
    ]
    readonly property list<MenuItem> optionItems: [
        MenuItem { property string optionKey: "thumbnail"; property bool showSwitch: true; property bool switchChecked: root.backend.formValue("downloads", "thumbnail") === "true"; text: "Thumbnail"; icon: "image" },
        MenuItem { property string optionKey: "lyrics"; property bool showSwitch: true; property bool switchChecked: root.mediaData.floating_visible === true; text: "Lyrics"; icon: "lyrics" },
        MenuItem { property string optionKey: "subs"; property bool showSwitch: true; property bool switchChecked: root.backend.formValue("downloads", "subs") === "true"; text: "Subtitles"; icon: "subtitles" },
        MenuItem { property string optionKey: "cover"; property bool showSwitch: true; property bool switchChecked: root.backend.formValue("downloads", "cover") === "true"; text: "Cover art"; icon: "album" }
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
            item.switchChecked = selectedVideoModes.indexOf(item.formatKey) >= 0;
        for (const item of audioItems)
            item.switchChecked = selectedAudioModes.indexOf(item.formatKey) >= 0;
        for (const item of optionItems) {
            if (item.optionKey === "lyrics")
                item.switchChecked = mediaData.floating_visible === true;
            else
                item.switchChecked = backend.formValue("downloads", item.optionKey) === "true";
        }
    }

    function toggleOption(key: string): void {
        if (key === "lyrics") {
            backend.runAction("media", mediaData.floating_visible === true ? "hide" : "show", {});
            return;
        }
        backend.setFormValue("downloads", key, backend.formValue("downloads", key) === "true" ? "false" : "true");
        updateMenuChecks();
    }

    function syncActiveMedia(): void {
        if (manualUrlSet)
            return;
        if (/^https?:\/\/[^\s]+$/.test(activeMediaUrl)) {
            backend.setFormValue("downloads", "url", activeMediaUrl);
            backend.clearDownloadProbe();
            probeTimer.restart();
            return;
        }
        if (!activeTitle.length || !activeArtist.length)
            return;
        const key = `${activeTitle}\u0000${activeArtist}\u0000${activeDurationMs}`;
        if (nowPlayingResolveKey === key)
            return;
        nowPlayingResolveKey = key;
        autoResolvedVideoUrl = "";
        backend.setFormValue("downloads", "url", "");
        backend.clearDownloadProbe();
        backend.resolveNowPlaying(activeTitle, activeArtist, activeDurationMs);
    }

    function applyNowPlayingResolution(): void {
        const detail = backend.nowPlayingResolveData;
        if (detail.resolved !== true
                || String(detail.title ?? "") !== activeTitle
                || String(detail.artist ?? "") !== activeArtist
                || Number(detail.duration_ms ?? 0) !== activeDurationMs)
            return;
        const url = String(detail.url ?? "");
        if (!/^https?:\/\/[^\s]+$/.test(url))
            return;
        autoResolvedVideoUrl = url;
        backend.setFormValue("downloads", "url", url);
        probeTimer.restart();
    }

    function syncFolderSelection(): void {
        selectedFolderIndex = savedFolders.indexOf(mediaOutput.text);
    }

    function saveCurrentFolder(): void {
        if (!backend.saveDownloadFolder(mediaOutput.text))
            return;
        savedFolders = backend.savedDownloadFolders();
        syncFolderSelection();
        locationSaved = true;
        savedFeedback.restart();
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

    function youtubeVideoUrl(rawUrl: string): string {
        const match = rawUrl.match(new RegExp("(?:i[.]ytimg[.]com|img[.]youtube[.]com)/vi(?:_webp)?/([A-Za-z0-9_-]{6,})/"));
        return match ? "https://www.youtube.com/watch?v=" + match[1] : "";
    }

    function selectThumbnailVideo(): void {
        if (manualUrlSet || !thumbnailVideoUrl.length || currentUrl === thumbnailVideoUrl)
            return;
        backend.setFormValue("downloads", "url", thumbnailVideoUrl);
        backend.clearDownloadProbe();
        thumbnailProbeTimer.restart();
    }

    onThumbnailVideoUrlChanged: selectThumbnailVideo()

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

    function presetVideoExtras(): string {
        const saveThumbnail = backend.formValue("downloads", "thumbnail") === "true";
        const subtitles = backend.formValue("downloads", "subs") === "true";
        return saveThumbnail && subtitles ? "thumbnail-subs" : saveThumbnail ? "thumbnail" : subtitles ? "subs" : "none";
    }

    function presetAudioExtras(): string {
        const saveThumbnail = backend.formValue("downloads", "thumbnail") === "true";
        const cover = backend.formValue("downloads", "cover") === "true";
        return cover && saveThumbnail ? "cover-thumbnail" : cover ? "cover" : saveThumbnail ? "thumbnail" : "none";
    }

    function downloadUpTo1080(): void {
        const extras = presetVideoExtras();
        backend.runTask("downloads", "download", {
            url: directVideoUrl,
            output: mediaOutput.text,
            modes: "video-1080",
            extras: extras,
            extras_by_mode: JSON.stringify({ "video-1080": extras })
        });
    }

    function downloadOriginalOpus(): void {
        const extras = presetAudioExtras();
        backend.runTask("downloads", "download", {
            url: directVideoUrl,
            output: mediaOutput.text,
            modes: "audio-opus",
            extras: extras,
            extras_by_mode: JSON.stringify({ "audio-opus": extras })
        });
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
                colour: Colours.palette.m3secondaryContainer
                textColour: Colours.palette.m3onSecondaryContainer
                disabled: root.downloadRunning
                ToolTip.visible: stateLayer.containsMouse
                ToolTip.text: "Choose video formats"
                Accessible.name: "Video formats"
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
                colour: Colours.palette.m3secondaryContainer
                textColour: Colours.palette.m3onSecondaryContainer
                disabled: root.downloadRunning
                ToolTip.visible: stateLayer.containsMouse
                ToolTip.text: "Choose audio formats"
                Accessible.name: "Audio formats"
                stateLayer.onClicked: {
                    root.backend.setFormValue("downloads", "type", "audio");
                    root.updateMenuChecks();
                }
                menu.onItemSelected: item => root.toggleMode("audio_formats", item.formatKey)
            }

            IconTextButton {
                id: quick1080Button
                anchors.left: videoSelector.left
                anchors.top: videoSelector.bottom
                anchors.topMargin: Tokens.spacing.small
                type: IconTextButton.Tonal
                icon: "download"
                text: "Up to 1080p + Best Audio"
                disabled: !root.hasDownloadTarget || root.backend.busy
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Download up to 1080p with best audio"
                ToolTip.visible: hovered
                ToolTip.text: "Best available video up to 1080p, merged with best audio"
                onClicked: root.downloadUpTo1080()
                Keys.onSpacePressed: event => { if (!disabled) root.downloadUpTo1080(); event.accepted = true; }
                Keys.onReturnPressed: event => { if (!disabled) root.downloadUpTo1080(); event.accepted = true; }
            }

            IconTextButton {
                id: quickOpusButton
                anchors.left: quick1080Button.left
                anchors.top: quick1080Button.bottom
                anchors.topMargin: Tokens.spacing.small
                type: IconTextButton.Tonal
                icon: "music_note"
                text: "Original Opus · Best Audio"
                disabled: !root.hasDownloadTarget || root.backend.busy
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Download original Opus best audio"
                ToolTip.visible: hovered
                ToolTip.text: "Best native YouTube audio, saved as Opus in a WebM file"
                onClicked: root.downloadOriginalOpus()
                Keys.onSpacePressed: event => { if (!disabled) root.downloadOriginalOpus(); event.accepted = true; }
                Keys.onReturnPressed: event => { if (!disabled) root.downloadOriginalOpus(); event.accepted = true; }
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
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Video URL"
                ToolTip.visible: hovered
                ToolTip.text: root.linkEntryOpen ? "Hide URL" : "Enter video URL"
                Keys.onSpacePressed: event => { clicked(); event.accepted = true; }
                Keys.onReturnPressed: event => { clicked(); event.accepted = true; }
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

                IconTextButton {
                    id: advancedButton

                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    type: IconTextButton.Tonal
                    icon: root.advancedExpanded ? "expand_more" : "tune"
                    text: "Options"
                    checked: root.advancedExpanded
                    isToggle: true
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: root.advancedExpanded ? "Close download options" : "Open download options"
                    ToolTip.visible: hovered
                    ToolTip.text: root.advancedExpanded ? "Close options" : "Open options"
                    onClicked: optionsMenu.expanded = !optionsMenu.expanded
                    Keys.onSpacePressed: event => { optionsMenu.expanded = !optionsMenu.expanded; event.accepted = true; }
                    Keys.onReturnPressed: event => { optionsMenu.expanded = !optionsMenu.expanded; event.accepted = true; }
                }

                Menu {
                    id: optionsMenu
                    attachTo: advancedButton
                    attachSideY: Menu.Bottom
                    thisSideY: Menu.Top
                    marginY: Tokens.spacing.small
                    items: root.optionItems
                    expanded: root.advancedExpanded
                    onExpandedChanged: root.advancedExpanded = expanded
                    onItemSelected: item => root.toggleOption(item.optionKey)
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
                id: downloadButton
                icon: "download"
                type: IconButton.Filled
                isRound: true
                disabled: (!root.hasDownloadTarget || root.downloadModes().length === 0 || root.backend.busy)
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Download selected formats"
                ToolTip.visible: hovered
                ToolTip.text: root.downloadModes().length ? "Download " + root.selectedSummary : "Choose a format first"
                Keys.onSpacePressed: event => { if (!disabled) clicked(); event.accepted = true; }
                Keys.onReturnPressed: event => { if (!disabled) clicked(); event.accepted = true; }
                onClicked: root.backend.runTask("downloads", "download", {
                    url: root.directVideoUrl,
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
                text: root.locationSaved ? "Saved" : "Save location"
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

        LyricsSection {
            backend: root.backend
            Layout.fillWidth: true
            Layout.minimumHeight: 280
            Layout.preferredHeight: 360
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

        Timer {
            id: thumbnailProbeTimer

            interval: 1
            repeat: false
            onTriggered: root.backend.probeDownload(root.thumbnailVideoUrl)
        }

        // Browser MPRIS metadata frequently arrives just after this page is
        // created. Retry a few times only during startup; this is not a
        // permanent poll.
        Timer {
            id: initialMediaSyncTimer

            interval: 700
            repeat: false
            onTriggered: {
                root.syncActiveMedia();
                if (!root.hasDownloadTarget && root.initialMediaSyncAttempts < 5) {
                    root.initialMediaSyncAttempts += 1;
                    restart();
                }
            }
        }

        Component.onCompleted: root.selectThumbnailVideo()

        Timer {
            id: savedFeedback
            interval: 1600
            onTriggered: root.locationSaved = false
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
            function onTrackArtistChanged(): void { root.syncActiveMedia(); }
        }

        Connections {
            target: root.backend
            function onFormStateChanged(): void { root.updateMenuChecks(); }
            function onDownloadFoldersChanged(): void {
                root.savedFolders = root.backend.savedDownloadFolders();
                root.syncFolderSelection();
            }
            function onNowPlayingResolveDataChanged(): void { root.applyNowPlayingResolution(); }
        }
    }

    Component.onCompleted: {
        pageActivated();
        savedFolders = backend.savedDownloadFolders();
        if (selectedVideoModes.length === 0 && selectedAudioModes.length === 0)
            backend.setFormValue("downloads", "video_formats", "video-best");
        syncActiveMedia();
        initialMediaSyncTimer.restart();
        if (/^https?:\/\/[^\s]+$/.test(currentUrl))
            probeTimer.restart();
        updateMenuChecks();
        syncFolderSelection();
    }

    onActivePlayerChanged: syncActiveMedia()

}
