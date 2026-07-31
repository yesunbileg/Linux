import QtQuick
import QtQuick.Dialogs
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
    title: "Downloads"

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.medium

        StyledText {
            Layout.fillWidth: true
            text: "Download video or audio as a one-shot task. Closing this window cancels its runner."
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        StyledTextField { id: url; Layout.fillWidth: true; placeholderText: "Video or playlist URL"; leadingIcon: "link" }
        RowLayout {
            Layout.fillWidth: true
            StyledTextField { id: output; Layout.fillWidth: true; placeholderText: "Output folder (default: ~/Downloads)"; leadingIcon: "folder" }
            TextButton { text: "Browse"; type: TextButton.Tonal; onClicked: outputPicker.open() }
        }
        StyledTextField { id: mode; Layout.fillWidth: true; text: "video-1080"; placeholderText: "Mode: video-1080, video-720, audio-m4a…"; leadingIcon: "movie" }
        StyledTextField { id: extras; Layout.fillWidth: true; text: "none"; placeholderText: "Extras: none, subs, thumbnail, cover…"; leadingIcon: "subtitles" }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            TextButton {
                text: "Start download"
                type: TextButton.Filled
                enabled: url.text.length > 0 && !root.backend.busy
                onClicked: root.backend.runTask("downloads", "download", {
                    url: url.text,
                    output: output.text,
                    mode: mode.text,
                    extras: extras.text
                })
            }
        }

        OutputCard { backend: root.backend }

        FolderDialog {
            id: outputPicker
            title: "Select download folder"
            onAccepted: output.text = decodeURIComponent(selectedFolder.toString().replace("file://", ""))
        }
    }

    Component.onCompleted: backend.refreshStatus("downloads")
}
