import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Media"
    property int tab: 0
    readonly property var activePlayer: Players.active
    readonly property string playerUrl: activePlayer?.xesam?.url ?? activePlayer?.trackUrl ?? ""
    readonly property string playerTitle: activePlayer?.xesam?.title ?? activePlayer?.trackTitle ?? ""
    readonly property string playerArt: activePlayer?.xesam?.artUrl ?? Players.getArtUrl(activePlayer) ?? ""

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        TabBar { Layout.fillWidth: true; currentIndex: root.tab; onCurrentIndexChanged: root.tab = currentIndex; TabButton { text: "Lyrics" }; TabButton { text: "YouTube Downloader" } }
        Loader {
            Layout.fillWidth: true; Layout.fillHeight: true; active: root.tab === 0
            sourceComponent: StyledRect {
                radius: Tokens.rounding.extraLarge; color: Colours.palette.m3primaryContainer
                ColumnLayout { anchors.centerIn: parent; spacing: Tokens.spacing.small; MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "lyrics"; color: Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge }; StyledText { Layout.alignment: Qt.AlignHCenter; text: playerTitle || "Nothing playing"; color: Colours.palette.m3onPrimaryContainer; font: Tokens.font.title.medium }; StyledText { Layout.alignment: Qt.AlignHCenter; text: playerUrl ? "Active player linked" : "Enter a URL in YouTube Downloader"; color: Colours.palette.m3onPrimaryContainer } }
            }
        }
        Loader {
            Layout.fillWidth: true; Layout.fillHeight: true; active: root.tab === 1
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.small
                StyledRect { Layout.fillWidth: true; implicitHeight: 180; radius: Tokens.rounding.extraLarge; color: Colours.palette.m3surfaceContainerHigh; Image { anchors.fill: parent; anchors.margins: 1; source: root.playerArt || backend.lastResult.detail?.thumbnail || ""; fillMode: Image.PreserveAspectCrop; visible: status === Image.Ready }; MaterialIcon { anchors.centerIn: parent; text: "movie"; color: Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge; visible: !parent.children[0].visible } }
                StyledTextField { id: url; Layout.fillWidth: true; text: backend.formValue("downloads", "url") || root.playerUrl; placeholderText: "https://…"; leadingIcon: "link"; enabled: !backend.busy; onTextEdited: backend.setFormValue("downloads", "url", text) }
                RowLayout { Layout.fillWidth: true; StyledText { Layout.fillWidth: true; text: backend.lastResult.detail?.title ?? ""; elide: Text.ElideRight }; TextButton { text: "Probe"; type: TextButton.Tonal; enabled: /^https?:\/\/[^\s]+$/.test(url.text) && !backend.busy; onClicked: backend.runAction("downloads", "probe", { url: url.text }) } }
                RowLayout { Layout.fillWidth: true; ComboBox { id: mediaType; Layout.fillWidth: true; model: ["Video", "Audio", "Playlist"]; onActivated: { backend.setFormValue("downloads", "type", ["video", "audio", "playlist"][currentIndex]); if (currentIndex === 2) backend.setFormValue("downloads", "quality", "Best") } }; ComboBox { id: quality; Layout.fillWidth: true; model: ["Best", "1080p", "720p", "480p"]; enabled: mediaType.currentIndex !== 2; onActivated: backend.setFormValue("downloads", "quality", model[currentIndex]) } }
                RowLayout { CheckBox { text: "Subtitles"; enabled: mediaType.currentIndex === 0; onToggled: backend.setFormValue("downloads", "subs", checked ? "true" : "false") }; CheckBox { text: "Thumbnail"; enabled: mediaType.currentIndex === 0; onToggled: backend.setFormValue("downloads", "thumbnail", checked ? "true" : "false") }; CheckBox { text: "Cover"; enabled: mediaType.currentIndex === 1; onToggled: backend.setFormValue("downloads", "cover", checked ? "true" : "false") }; CheckBox { text: "Use browser session"; onToggled: backend.setFormValue("downloads", "browser_session", checked ? "auto" : "none") } }
                RowLayout { Layout.fillWidth: true; StyledTextField { id: folder; Layout.fillWidth: true; text: backend.formValue("downloads", "output"); placeholderText: "Save folder"; leadingIcon: "folder"; onTextEdited: backend.setFormValue("downloads", "output", text) }; TextButton { text: "Download"; type: TextButton.Filled; enabled: /^https?:\/\/[^\s]+$/.test(url.text) && !backend.busy; onClicked: backend.runTask("downloads", "download", { url: url.text, output: folder.text, mode: mediaType.currentIndex === 1 ? "audio-m4a" : mediaType.currentIndex === 2 ? "playlist" : quality.currentIndex === 3 ? "video-480" : quality.currentIndex === 2 ? "video-720" : quality.currentIndex === 1 ? "video-1080" : "video-best", extras: [backend.formValue("downloads", "subs") === "true" ? "subs" : "", backend.formValue("downloads", "thumbnail") === "true" ? "thumbnail" : "", backend.formValue("downloads", "cover") === "true" ? "cover" : ""].filter(Boolean).join(",") || "none", browser_session: backend.formValue("downloads", "browser_session", "none") }) } }
                OutputCard { backend: backend; moduleName: "downloads" }
            }
        }
    }
    Component.onCompleted: backend.refreshStatus("downloads")
}
