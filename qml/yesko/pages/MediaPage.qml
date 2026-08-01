pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import QtQuick.Window
import Caelestia.Config
import qs.components
import qs.modules.nexus.common
import qs.modules.yesko.components
import qs.modules.yesko.design
import qs.modules.yesko.visuals

PageBase {
    id: root
    required property var backend
    title: "Media"

    property bool lyricsEditMode: false
    property bool resetPreview: false
    property var previousGeometry: ({})
    property bool undoAvailable: false

    readonly property var media: backend.moduleData("media")
    readonly property var downloads: backend.moduleData("downloads")
    readonly property bool mediaKnown: backend.statusCache.media !== undefined || backend.snapshotData.modules?.media !== undefined
    readonly property bool downloadsKnown: backend.statusCache.downloads !== undefined || backend.snapshotData.modules?.downloads !== undefined
    readonly property bool mediaFailed: mediaKnown && media.ok === false
    readonly property bool downloadsFailed: downloadsKnown && (downloads.ok === false || downloads.health === "fail")
    readonly property bool compact: width < DesignMetrics.compactContentWidth
    readonly property string downloadType: backend.formValue("downloads", "type", "video")
    readonly property string downloadQuality: backend.formValue("downloads", "quality", "Best")
    readonly property string downloadUrl: backend.formValue("downloads", "url", "")
    readonly property string downloadOutput: backend.formValue("downloads", "output", "")
    readonly property bool validUrl: backend.isValidHttpUrl(downloadUrl)
    readonly property bool activeDownload: backend.busy && backend.operationModule === "downloads" && backend.operationAction === "download"
    readonly property var recentDownload: backend.operationHistory.find(operation => operation.module === "downloads" && operation.action === "download") ?? ({})
    readonly property var shownDownloadOperation: activeDownload ? backend.activeOperation : recentDownload
    readonly property string downloadState: activeDownload ? (backend.operationState === "waiting" ? "waiting" : "running") : String(recentDownload.state ?? "idle")
    readonly property bool outputInaccessible: downloadState === "error" && /folder|permission|denied|directory/i.test(String(recentDownload.summary ?? ""))
    readonly property var qualityOptions: downloadType === "audio"
        ? [{ id: "M4A", label: "M4A", icon: "audio_file" }, { id: "MP3", label: "MP3", icon: "graphic_eq" }]
        : [{ id: "Best", label: "Best", icon: "auto_awesome" }, { id: "1080p", label: "1080", icon: "hd" }, { id: "720p", label: "720", icon: "high_quality" }, { id: "480p", label: "480", icon: "sd" }]

    function setDownloadType(type: string): void {
        backend.setFormValue("downloads", "type", type);
        if (type === "audio" && !["M4A", "MP3"].includes(downloadQuality))
            backend.setFormValue("downloads", "quality", "M4A");
        else if (type !== "audio" && !["Best", "1080p", "720p", "480p"].includes(downloadQuality))
            backend.setFormValue("downloads", "quality", "Best");
    }

    function toggleExtra(name: string): void {
        backend.setFormValue("downloads", name, backend.formValue("downloads", name, "false") === "true" ? "false" : "true");
    }

    function extrasValue(): string {
        const values = [];
        if (backend.formValue("downloads", "subs", "false") === "true") values.push("subs");
        if (backend.formValue("downloads", "thumbnail", "false") === "true") values.push("thumbnail");
        if (backend.formValue("downloads", "cover", "false") === "true") values.push("cover");
        return values.length ? values.join(",") : "none";
    }

    function downloadMode(): string {
        if (downloadType === "audio")
            return downloadQuality === "MP3" ? "audio-mp3" : "audio-m4a";
        if (downloadType === "playlist")
            return "playlist";
        return downloadQuality === "1080p" ? "video-1080"
             : downloadQuality === "720p" ? "video-720"
             : downloadQuality === "480p" ? "video-480" : "video-best";
    }

    function startDownload(): void {
        if (!validUrl || backend.busy)
            return;
        backend.runTask("downloads", "download", {
            url: downloadUrl,
            output: downloadOutput,
            mode: downloadMode(),
            extras: extrasValue()
        }, "media");
    }

    function applyLyricsGeometry(value: var): void {
        previousGeometry = {
            x: Number(media.geometry?.x ?? 820), y: Number(media.geometry?.y ?? 96),
            width: Number(media.geometry?.width ?? 420), height: Number(media.geometry?.height ?? 360)
        };
        undoAvailable = false;
        backend.runAction("media", "geometry_set", value, "media");
    }

    function requestReset(): void {
        previousGeometry = {
            x: Number(media.geometry?.x ?? 820), y: Number(media.geometry?.y ?? 96),
            width: Number(media.geometry?.width ?? 420), height: Number(media.geometry?.height ?? 360)
        };
        if (lyricsPreview.dirty) {
            backend.requestConfirmation(
                "media", "reset", {}, false,
                "Discard edits and restore lyrics?",
                "The unsaved layout edit will be discarded and the default position restored.",
                "Floating lyrics position and size.",
                "Use Undo after reset to restore the previous saved geometry.",
                false, "media"
            );
        } else {
            backend.runAction("media", "reset", {}, "media");
        }
    }

    function undoLyricsGeometry(): void {
        if (!undoAvailable || Object.keys(previousGeometry).length === 0)
            return;
        undoAvailable = false;
        backend.runAction("media", "geometry_set", previousGeometry, "media");
    }

    function consumeRequestedFocus(): void {
        if (!visible || backend.requestedFocusPage !== "media")
            return;
        if (backend.requestedFocusControl === "download-url")
            urlField.forceActiveFocus();
        else
            lyricsVisibilityButton.forceActiveFocus();
        backend.clearPageFocus("media", backend.requestedFocusControl);
    }

    Flickable {
        id: pageScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: pageGrid.implicitHeight + DesignMetrics.pageBottomPaddingFor(root.width)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        GridLayout {
            id: pageGrid
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(root.cappedWidth, pageScroll.width)
            columns: root.compact ? 1 : 12
            columnSpacing: DesignMetrics.gridGapFor(root.width)
            rowSpacing: DesignMetrics.gridGapFor(root.width)

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 5
                Layout.minimumHeight: 500
                Layout.preferredHeight: DesignMetrics.responsiveValue(500, 530, 560, root.width, root.height)
                active: backend.busy && backend.operationModule === "media"
                error: root.mediaFailed

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Floating lyrics"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                        VisualActionButton {
                            id: lyricsVisibilityButton
                            text: root.media.floating_visible === true ? "Hide" : "Show"
                            icon: root.media.floating_visible === true ? "visibility_off" : "visibility"
                            kind: "text"
                            enabled: root.mediaKnown && !root.mediaFailed && !root.backend.busy
                            onClicked: root.backend.runAction("media", root.media.floating_visible === true ? "hide" : "show", {}, "media")
                        }
                    }
                    LoadingSkeleton { Layout.fillWidth: true; Layout.fillHeight: true; visible: !root.mediaKnown }
                    InlineMessage { Layout.fillWidth: true; visible: root.mediaFailed; severity: "error"; title: "Lyrics status is unavailable"; message: root.media.error ?? "The floating lyrics state could not be read."; actionText: "Try again"; onActionTriggered: root.backend.refreshStatus("media") }
                    LyricsPreview {
                        id: lyricsPreview
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: DesignMetrics.responsiveValue(320, 400, 470, root.width, root.height)
                        Layout.preferredHeight: DesignMetrics.responsiveValue(250, 300, 340, root.width, root.height)
                        visible: root.mediaKnown && !root.mediaFailed
                        geometry: root.media.geometry ?? ({ x: 820, y: 96, width: 420, height: 360 })
                        screenWidth: Math.max(1, Screen.width)
                        screenHeight: Math.max(1, Screen.height)
                        lyricsVisible: root.media.floating_visible === true
                        transparentBackground: root.media.transparent_background !== false
                        editMode: root.lyricsEditMode
                        resetGhost: root.resetPreview
                        reducedMotion: MotionTokens.reducedMotion
                        onApplyRequested: value => { root.applyLyricsGeometry(value); root.lyricsEditMode = false; }
                        onCancelRequested: root.lyricsEditMode = false
                    }
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: DesignMetrics.space12
                        ModeTile { modeId: "transparent"; label: "Transparent"; icon: "format_color_reset"; tileWidth: 150; tileHeight: 88; selected: root.media.transparent_background !== false; enabled: !root.backend.busy; onSelectedByUser: root.backend.runAction("media", "background_off", {}, "media") }
                        ModeTile { modeId: "solid"; label: "Solid"; icon: "rectangle"; tileWidth: 150; tileHeight: 88; selected: root.media.transparent_background === false; enabled: !root.backend.busy; onSelectedByUser: root.backend.runAction("media", "background_on", {}, "media") }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        VisualActionButton { text: root.lyricsEditMode ? "Finish editing" : "Edit layout"; icon: "open_with"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.lyricsEditMode = !root.lyricsEditMode }
                        VisualActionButton { text: root.media.library_available === true ? "Open library" : "Library unavailable"; icon: "library_music"; kind: "text"; enabled: root.media.library_available === true && !root.backend.busy; onClicked: root.backend.runAction("media", "library", {}, "media") }
                        VisualActionButton { text: root.resetPreview ? "Hide default" : "Preview default"; icon: "restart_alt"; kind: "text"; enabled: !root.backend.busy; onClicked: root.resetPreview = !root.resetPreview }
                        Item { Layout.fillWidth: true }
                        VisualActionButton { visible: root.resetPreview; text: "Restore default"; icon: "restore"; kind: "danger"; enabled: !root.backend.busy; onClicked: root.requestReset() }
                    }
                    InlineMessage { Layout.fillWidth: true; visible: root.undoAvailable; severity: "success"; title: "Lyrics layout reset"; message: "The default position and size are active."; actionText: "Undo"; onActionTriggered: root.undoLyricsGeometry() }
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 7
                Layout.minimumHeight: 500
                Layout.preferredHeight: DesignMetrics.responsiveValue(500, 560, 600, root.width, root.height)
                active: root.activeDownload
                error: root.downloadsFailed || root.downloadState === "error"

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    Text { Layout.fillWidth: true; text: "Download media"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                    LoadingSkeleton { Layout.fillWidth: true; Layout.preferredHeight: 92; visible: !root.downloadsKnown }
                    InlineMessage { Layout.fillWidth: true; visible: root.downloadsFailed; severity: "error"; title: "Downloader is unavailable"; message: root.downloads.humanSummary ?? root.downloads.error ?? "The downloader check failed."; actionText: "Try again"; onActionTriggered: root.backend.refreshStatus("downloads") }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 92
                        visible: root.downloadsKnown
                        radius: DesignMetrics.radiusControl
                        color: ThemeRoles.surface
                        border.width: urlField.activeFocus || root.validUrl ? 2 : 1
                        border.color: root.downloadUrl.length > 0 && !root.validUrl ? ThemeRoles.error : root.validUrl ? ThemeRoles.success : urlField.activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                        RowLayout {
                            anchors.fill: parent
                            anchors.margins: DesignMetrics.space12
                            spacing: DesignMetrics.space12
                            MaterialIcon { text: root.downloadUrl.length > 0 && !root.validUrl ? "link_off" : "link"; color: root.downloadUrl.length > 0 && !root.validUrl ? ThemeRoles.error : ThemeRoles.accent; fontStyle: Tokens.font.icon.medium }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: DesignMetrics.space2
                                Text { text: "Video link"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                                TextField {
                                    id: urlField
                                    Layout.fillWidth: true
                                    text: root.downloadUrl
                                    placeholderText: "https://…"
                                    color: ThemeRoles.textPrimary
                                    selectByMouse: true
                                    background: null
                                    enabled: !root.backend.busy
                                    onTextEdited: root.backend.setFormValue("downloads", "url", text.trim())
                                }
                            }
                            VisualActionButton { text: "Paste"; icon: "content_paste"; kind: "text"; minimumButtonWidth: 88; enabled: !root.backend.busy; onClicked: { urlField.forceActiveFocus(); urlField.selectAll(); urlField.paste(); } }
                        }
                    }
                    Text { Layout.fillWidth: true; visible: root.downloadUrl.length > 0 && !root.validUrl; text: "This link is not valid"; color: ThemeRoles.error; font.pixelSize: DesignMetrics.labelText }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space20
                        DownloadVisual {
                            Layout.preferredWidth: 260
                            Layout.preferredHeight: 168
                            state: root.downloadState
                            mediaType: root.downloadType
                            url: root.downloadUrl
                            progress: Number(root.shownDownloadOperation.progress ?? -1)
                            progressReliable: root.shownDownloadOperation.progressReliable === true
                            reducedMotion: MotionTokens.reducedMotion
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: DesignMetrics.space12
                            Text { text: "Type"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                            RowLayout {
                                spacing: DesignMetrics.space8
                                ModeTile { modeId: "video"; label: "Video"; icon: "movie"; tileWidth: 112; tileHeight: 72; selected: root.downloadType === "video"; enabled: !root.backend.busy; onSelectedByUser: root.setDownloadType("video") }
                                ModeTile { modeId: "audio"; label: "Audio"; icon: "music_note"; tileWidth: 112; tileHeight: 72; selected: root.downloadType === "audio"; enabled: !root.backend.busy; onSelectedByUser: root.setDownloadType("audio") }
                                ModeTile { modeId: "playlist"; label: "Playlist"; icon: "playlist_play"; tileWidth: 112; tileHeight: 72; selected: root.downloadType === "playlist"; enabled: !root.backend.busy; onSelectedByUser: root.setDownloadType("playlist") }
                            }
                        }
                    }

                    Text { text: root.downloadType === "audio" ? "Audio format" : "Quality"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                    Item {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.compact ? 76 : 170
                        visible: root.downloadType !== "playlist"
                        Loader {
                            anchors.fill: parent
                            sourceComponent: root.compact ? compactQuality : orbitQuality
                        }
                        Component {
                            id: orbitQuality
                            Item {
                                OrbitSelector {
                                    anchors.centerIn: parent
                                    width: 280
                                    height: 170
                                    orbitRadius: 112
                                    startAngle: 200
                                    sweepAngle: 140
                                    targetSize: 64
                                    options: root.qualityOptions
                                    selectedId: root.downloadQuality
                                    loading: root.activeDownload
                                    onSelected: quality => root.backend.setFormValue("downloads", "quality", quality)
                                }
                            }
                        }
                        Component {
                            id: compactQuality
                            RowLayout {
                                spacing: DesignMetrics.space8
                                Repeater {
                                    model: root.qualityOptions
                                    delegate: ModeTile { required property var modelData; modeId: modelData.id; label: modelData.label; icon: modelData.icon; tileWidth: 72; tileHeight: 64; selected: root.downloadQuality === modelData.id; enabled: !root.backend.busy; onSelectedByUser: quality => root.backend.setFormValue("downloads", "quality", quality) }
                                }
                            }
                        }
                    }
                    InlineMessage { Layout.fillWidth: true; visible: root.downloadType === "playlist"; severity: "information"; title: "Playlist download"; message: "The downloader will use its supported playlist quality rules." }

                    Text { text: "Extras"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                    RowLayout {
                        spacing: DesignMetrics.space8
                        ModeTile { modeId: "subs"; label: "Subtitles"; icon: "closed_caption"; tileWidth: 84; tileHeight: 64; selected: root.backend.formValue("downloads", "subs", "false") === "true"; enabled: !root.backend.busy; onSelectedByUser: root.toggleExtra("subs") }
                        ModeTile { modeId: "thumbnail"; label: "Thumbnail"; icon: "image"; tileWidth: 84; tileHeight: 64; selected: root.backend.formValue("downloads", "thumbnail", "false") === "true"; enabled: !root.backend.busy; onSelectedByUser: root.toggleExtra("thumbnail") }
                        ModeTile { modeId: "cover"; label: "Cover"; icon: "album"; tileWidth: 84; tileHeight: 64; selected: root.backend.formValue("downloads", "cover", "false") === "true"; enabled: !root.backend.busy; onSelectedByUser: root.toggleExtra("cover") }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space12
                        MaterialIcon { text: "folder"; color: ThemeRoles.textSecondary; fontStyle: Tokens.font.icon.medium }
                        Text { Layout.fillWidth: true; text: root.downloadOutput.length ? root.downloadOutput : "~/Downloads"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; elide: Text.ElideMiddle; Tooltip { requested: folderHover.hovered || parent.activeFocus; text: root.downloadOutput.length ? root.downloadOutput : "~/Downloads"; anchors.top: parent.bottom; anchors.topMargin: DesignMetrics.space8 } HoverHandler { id: folderHover } }
                        VisualActionButton { text: "Choose folder"; icon: "folder_open"; kind: "text"; enabled: !root.backend.busy; onClicked: outputPicker.open() }
                    }
                    FolderDialog { id: outputPicker; title: "Choose download folder"; onAccepted: root.backend.setFormValue("downloads", "output", decodeURIComponent(selectedFolder.toString().replace("file://", ""))) }

                    InlineMessage { Layout.fillWidth: true; visible: root.outputInaccessible; severity: "error"; title: "The save folder is not accessible"; message: root.recentDownload.summary ?? "Choose another folder and try again."; actionText: "Choose folder"; onActionTriggered: outputPicker.open() }
                    InlineMessage { Layout.fillWidth: true; visible: ["success", "cancelled", "error"].includes(root.downloadState) && !root.outputInaccessible; severity: root.downloadState === "success" ? "success" : root.downloadState === "cancelled" ? "warning" : "error"; title: root.downloadState === "success" ? "Download complete" : root.downloadState === "cancelled" ? "Download cancelled" : "Download failed"; message: root.recentDownload.summary ?? (root.downloadState === "success" ? "The media was saved." : root.downloadState === "cancelled" ? "The running download was stopped." : "Check the details and try again.") }
                    VisualActionButton {
                        Layout.preferredWidth: 176
                        Layout.preferredHeight: 48
                        Layout.alignment: Qt.AlignRight
                        text: root.activeDownload ? "Downloading…" : "Start download"
                        icon: "download"
                        kind: "primary"
                        loading: root.activeDownload
                        enabled: root.validUrl && root.downloadsKnown && !root.downloadsFailed && !root.backend.busy
                        onClicked: root.startDownload()
                    }
                }
            }
        }

        Connections {
        target: backend
        function onOperationFinished(): void {
            const completed = backend.operationHistory[0] ?? ({});
            if (completed.ownerPage !== "media")
                return;
            if (completed.module === "media" && completed.action === "reset" && completed.state === "success") {
                root.resetPreview = false;
                root.lyricsEditMode = false;
                root.undoAvailable = Object.keys(root.previousGeometry).length > 0;
            } else if (completed.module === "media" && completed.action === "geometry_set" && completed.state === "success") {
                root.lyricsEditMode = false;
            }
        }
        function onRequestedFocusControlChanged(): void { Qt.callLater(root.consumeRequestedFocus); }
        }
    }

    Component.onCompleted: {
        backend.refreshStatus("media");
        backend.refreshStatus("downloads");
        Qt.callLater(root.consumeRequestedFocus);
    }
    onVisibleChanged: if (visible) Qt.callLater(root.consumeRequestedFocus)
}
