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
            StyledTextField { id: source; Layout.fillWidth: true; placeholderText: "PNG frame folder"; leadingIcon: "folder_open" }
            TextButton { text: "Browse"; type: TextButton.Tonal; onClicked: sourcePicker.open() }
        }
        StyledTextField { id: anchor; Layout.fillWidth: true; text: "center"; placeholderText: "Anchor: left or center"; leadingIcon: "align_horizontal_center" }
        RowLayout {
            Layout.fillWidth: true
            StyledTextField { id: anchorX; Layout.fillWidth: true; placeholderText: "Anchor X (optional)" }
            StyledTextField { id: footLine; Layout.fillWidth: true; placeholderText: "Foot line (optional)" }
        }
        RowLayout {
            Layout.fillWidth: true
            StyledTextField { id: preset; Layout.fillWidth: true; placeholderText: "Preset (optional: jump)" }
            StyledTextField { id: range; Layout.fillWidth: true; placeholderText: "Range (optional: 1:5)" }
            StyledTextField { id: fps; Layout.fillWidth: true; placeholderText: "Preview FPS" }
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
        ActionRow { first: true; label: "Syncthing"; description: "Open the local Web UI"; icon: "sync"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "syncthing", {}) }
        ActionRow { label: "Codex"; description: "Open the installed Codex CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_codex", {}) }
        ActionRow { label: "Claude"; description: "Open the installed Claude CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_claude", {}) }
        ActionRow { last: true; label: "Gemini"; description: "Open the installed Gemini CLI"; icon: "smart_toy"; buttonText: "Open"; onTriggered: root.backend.runAction("tools", "ai_gemini", {}) }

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
            onAccepted: source.text = decodeURIComponent(selectedFolder.toString().replace("file://", ""))
        }
    }

    Component.onCompleted: backend.refreshStatus("tools")
}
