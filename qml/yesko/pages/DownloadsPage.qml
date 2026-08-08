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

        StyledText { text: "Video URL"; color: Colours.palette.m3onSurfaceVariant }
        StyledTextField { id: url; Layout.fillWidth: true; text: root.backend.formValue("downloads", "url"); placeholderText: "https://…"; leadingIcon: "link"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("downloads", "url", text) }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true
                StyledText { text: "Output folder"; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField { id: output; Layout.fillWidth: true; text: root.backend.formValue("downloads", "output"); placeholderText: "Default: ~/Downloads"; leadingIcon: "folder"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("downloads", "output", text) }
            }
            TextButton { text: "Browse"; type: TextButton.Tonal; enabled: !root.backend.busy; onClicked: outputPicker.open() }
        }
        StyledText { text: "Format / quality"; color: Colours.palette.m3onSurfaceVariant }
        StyledTextField { id: mode; Layout.fillWidth: true; text: root.backend.formValue("downloads", "mode"); placeholderText: "video-1080, video-720, audio-m4a…"; leadingIcon: "movie"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("downloads", "mode", text) }
        StyledText { text: "Extras"; color: Colours.palette.m3onSurfaceVariant }
        StyledTextField { id: extras; Layout.fillWidth: true; text: root.backend.formValue("downloads", "extras"); placeholderText: "none, subs, thumbnail, cover…"; leadingIcon: "subtitles"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("downloads", "extras", text) }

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
            onAccepted: { output.text = decodeURIComponent(selectedFolder.toString().replace("file://", "")); root.backend.setFormValue("downloads", "output", output.text) }
        }
    }

    function pageActivated(): void { backend.refreshStatus("downloads"); }
    Component.onCompleted: pageActivated()
}
