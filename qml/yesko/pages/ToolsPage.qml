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
    title: "Tools"

    readonly property var data: backend.moduleData("tools")

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Zugeer Align" }
        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: sourceRow.implicitHeight + Tokens.padding.medium * 2
            RowLayout {
                id: sourceRow
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium
                MaterialIcon { text: "folder_open"; color: Colours.palette.m3onSurfaceVariant }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText { text: "PNG frame folder"; font: Tokens.font.body.small }
                    StyledTextField { id: source; Layout.fillWidth: true; text: root.backend.formValue("align", "source"); placeholderText: "Select a folder"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "source", text) }
                }
                TextButton { text: "Browse"; type: TextButton.Tonal; enabled: !root.backend.busy; onClicked: sourcePicker.open() }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: alignSettings.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: alignSettings
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    MaterialIcon { text: "align_horizontal_center"; color: Colours.palette.m3onSurfaceVariant }
                    StyledTextField { id: anchor; Layout.fillWidth: true; text: root.backend.formValue("align", "anchor"); placeholderText: "Anchor: left or center"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "anchor", text) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField { id: anchorX; Layout.fillWidth: true; text: root.backend.formValue("align", "anchor_x"); placeholderText: "Anchor X"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "anchor_x", text) }
                    StyledTextField { id: footLine; Layout.fillWidth: true; text: root.backend.formValue("align", "foot_line"); placeholderText: "Foot line"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "foot_line", text) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField { id: preset; Layout.fillWidth: true; text: root.backend.formValue("align", "preset"); placeholderText: "Preset: jump"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "preset", text) }
                    StyledTextField { id: range; Layout.fillWidth: true; text: root.backend.formValue("align", "range"); placeholderText: "Range: 1:5"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "range", text) }
                    StyledTextField { id: fps; Layout.fillWidth: true; text: root.backend.formValue("align", "fps"); placeholderText: "FPS"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "fps", text) }
                }
            }
        }

        ActionRow {
            last: true
            label: "Align frames"
            description: "Apply the selected frame alignment settings"
            icon: "animation"
            buttonText: "Run"
            actionEnabled: source.text.length > 0 && !root.backend.busy
            onTriggered: root.backend.runTask("tools", "align", {
                    source: source.text,
                    anchor: anchor.text,
                    anchor_x: anchorX.text,
                    foot_line: footLine.text,
                    preset: preset.text,
                    range: range.text,
                    fps: fps.text
                })
        }

        SectionHeader { text: "AI launchers" }
        ActionRow { first: true; actionEnabled: !root.backend.busy; label: "Codex"; description: "Open the installed Codex CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_codex", {}) }
        ActionRow { actionEnabled: !root.backend.busy; label: "Claude"; description: "Open the installed Claude CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_claude", {}) }
        ActionRow { last: true; actionEnabled: !root.backend.busy; label: "Gemini"; description: "Open the installed Gemini CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_gemini", {}) }

        OutputCard { backend: root.backend; moduleName: "tools" }

        FolderDialog {
            id: sourcePicker
            title: "Select PNG frame folder"
            onAccepted: { source.text = decodeURIComponent(selectedFolder.toString().replace("file://", "")); root.backend.setFormValue("align", "source", source.text) }
        }
    }

    function pageActivated(): void { backend.refreshStatus("tools"); }
    Component.onCompleted: pageActivated()
}
