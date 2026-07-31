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
        spacing: Tokens.spacing.small

        SectionHeader { first: true; text: "Zugeer Align" }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout { Layout.fillWidth: true; StyledText { text: "PNG frame folder"; color: Colours.palette.m3onSurfaceVariant }; StyledTextField { id: source; Layout.fillWidth: true; text: root.backend.formValue("align", "source"); placeholderText: "Select a folder"; leadingIcon: "folder_open"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "source", text) } }
            TextButton { text: "Browse"; type: TextButton.Tonal; enabled: !root.backend.busy; onClicked: sourcePicker.open() }
        }
        StyledText { text: "Anchor"; color: Colours.palette.m3onSurfaceVariant }
        StyledTextField { id: anchor; Layout.fillWidth: true; text: root.backend.formValue("align", "anchor"); placeholderText: "left or center"; leadingIcon: "align_horizontal_center"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "anchor", text) }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout { Layout.fillWidth: true; StyledText { text: "Anchor X"; color: Colours.palette.m3onSurfaceVariant }; StyledTextField { id: anchorX; Layout.fillWidth: true; text: root.backend.formValue("align", "anchor_x"); placeholderText: "Optional"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "anchor_x", text) } }
            ColumnLayout { Layout.fillWidth: true; StyledText { text: "Foot line"; color: Colours.palette.m3onSurfaceVariant }; StyledTextField { id: footLine; Layout.fillWidth: true; text: root.backend.formValue("align", "foot_line"); placeholderText: "Optional"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "foot_line", text) } }
        }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout { Layout.fillWidth: true; StyledText { text: "Preset"; color: Colours.palette.m3onSurfaceVariant }; StyledTextField { id: preset; Layout.fillWidth: true; text: root.backend.formValue("align", "preset"); placeholderText: "Optional: jump"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "preset", text) } }
            ColumnLayout { Layout.fillWidth: true; StyledText { text: "Range"; color: Colours.palette.m3onSurfaceVariant }; StyledTextField { id: range; Layout.fillWidth: true; text: root.backend.formValue("align", "range"); placeholderText: "Optional: 1:5"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "range", text) } }
            ColumnLayout { Layout.fillWidth: true; StyledText { text: "Preview FPS"; color: Colours.palette.m3onSurfaceVariant }; StyledTextField { id: fps; Layout.fillWidth: true; text: root.backend.formValue("align", "fps"); placeholderText: "Optional"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "fps", text) } }
        }
        RowLayout {
            Layout.alignment: Qt.AlignRight
            TextButton {
                text: "Align frames"
                type: TextButton.Filled
                enabled: source.text.length > 0 && !root.backend.busy
                onClicked: root.backend.runTask("tools", "align", {
                    source: source.text,
                    anchor: anchor.text,
                    anchor_x: anchorX.text,
                    foot_line: footLine.text,
                    preset: preset.text,
                    range: range.text,
                    fps: fps.text
                })
            }
        }

        SectionHeader { text: "Launchers" }
        ActionRow { first: true; actionEnabled: !root.backend.busy; label: "Syncthing"; description: "Open the local Web UI"; icon: "sync"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "syncthing", {}) }
        ActionRow { actionEnabled: !root.backend.busy; label: "Codex"; description: "Open the installed Codex CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_codex", {}) }
        ActionRow { actionEnabled: !root.backend.busy; label: "Claude"; description: "Open the installed Claude CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_claude", {}) }
        ActionRow { last: true; actionEnabled: !root.backend.busy; label: "Gemini"; description: "Open the installed Gemini CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_gemini", {}) }

        SectionHeader { text: "Other checklist" }
        Repeater {
            model: root.data.checklist ?? []
            ToggleRow {
                required property var modelData
                required property int index
                first: index === 0
                last: index === (root.data.checklist?.length ?? 0) - 1
                text: modelData.label
                checked: modelData.checked === true
                onToggled: root.backend.runAction("tools", "checklist_toggle", { index: index })
            }
        }

        OutputCard { backend: root.backend }

        FolderDialog {
            id: sourcePicker
            title: "Select PNG frame folder"
            onAccepted: { source.text = decodeURIComponent(selectedFolder.toString().replace("file://", "")); root.backend.setFormValue("align", "source", source.text) }
        }
    }

    Component.onCompleted: backend.refreshStatus("tools")
}
