import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Utilities"

    readonly property var data: backend.moduleData("tools")
    readonly property var available: data.tools ?? ({})
    property bool alignAdvanced
    readonly property bool rangeValid: range.text.length === 0 || /^\d+:\d+$/.test(range.text)

    function pageActivated(): void { backend.refreshStatus("tools"); }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Process { id: screenshotEditor; command: ["caelestia", "screenshot", "-r", "-f"] }

        SectionHeader { first: true; text: "Align animation frames" }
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
                MaterialIcon { text: "folder_open"; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField { id: source; Layout.fillWidth: true; text: root.backend.formValue("align", "source"); placeholderText: "PNG frame folder"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("align", "source", text) }
                TextButton { text: "Choose…"; type: TextButton.Tonal; enabled: !root.backend.busy; onClicked: sourcePicker.open() }
            }
        }
        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: commonOptions.implicitHeight + Tokens.padding.medium * 2
            RowLayout {
                id: commonOptions
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased
                StyledText { text: "Preset"; color: Colours.palette.m3onSurfaceVariant }
                ComboBox {
                    id: preset
                    Layout.fillWidth: true
                    model: ["None", "Jump"]
                    currentIndex: root.backend.formValue("align", "preset") === "jump" ? 1 : 0
                    enabled: !root.backend.busy
                    onActivated: root.backend.setFormValue("align", "preset", currentIndex === 1 ? "jump" : "")
                }
                TextButton {
                    text: "Run"
                    type: TextButton.Filled
                    enabled: root.available.align === true && source.text.trim().length > 0 && root.rangeValid && !root.backend.busy
                    onClicked: root.backend.runTask("tools", "align", { source: source.text, anchor: anchorLeft.checked ? "left" : "center", anchor_x: anchorX.text, foot_line: footLine.text, preset: preset.currentIndex === 1 ? "jump" : "", range: range.text, fps: String(fps.value) })
                }
            }
        }
        TextButton { text: root.alignAdvanced ? "Hide advanced" : "Advanced"; type: TextButton.Text; onClicked: root.alignAdvanced = !root.alignAdvanced }
        ConnectedRect {
            visible: root.alignAdvanced
            Layout.fillWidth: true
            implicitHeight: advancedLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: advancedLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium
                StyledText { text: "Anchor"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                ButtonGroup { id: anchorGroup }
                RowLayout {
                    StyledRadioButton { id: anchorCenter; text: "Center"; checked: root.backend.formValue("align", "anchor", "center") !== "left"; ButtonGroup.group: anchorGroup; onClicked: root.backend.setFormValue("align", "anchor", "center") }
                    StyledRadioButton { id: anchorLeft; text: "Left"; checked: root.backend.formValue("align", "anchor", "center") === "left"; ButtonGroup.group: anchorGroup; onClicked: root.backend.setFormValue("align", "anchor", "left") }
                }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField { id: anchorX; Layout.fillWidth: true; text: root.backend.formValue("align", "anchor_x"); placeholderText: "Anchor X (optional)"; validator: IntValidator { bottom: 0 } onTextEdited: root.backend.setFormValue("align", "anchor_x", text) }
                    StyledTextField { id: footLine; Layout.fillWidth: true; text: root.backend.formValue("align", "foot_line"); placeholderText: "Foot line (optional)"; validator: IntValidator { bottom: 0 } onTextEdited: root.backend.setFormValue("align", "foot_line", text) }
                }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField { id: range; Layout.fillWidth: true; text: root.backend.formValue("align", "range"); placeholderText: "Frame range, e.g. 1:5"; onTextEdited: root.backend.setFormValue("align", "range", text) }
                    StyledText { visible: !root.rangeValid; text: "Use start:end"; color: Colours.palette.m3error; font: Tokens.font.label.small }
                    StyledText { text: "FPS"; color: Colours.palette.m3onSurfaceVariant }
                    StyledSpinBox { id: fps; from: 1; to: 240; value: Number(root.backend.formValue("align", "fps", "24")) || 24; onValueModified: root.backend.setFormValue("align", "fps", String(value)) }
                }
            }
        }

        SectionHeader { text: "Launchers" }
        ActionRow { first: true; label: "Screenshot editor"; description: "Capture a region and annotate it"; icon: "edit"; buttonText: "Open"; actionEnabled: !screenshotEditor.running; onTriggered: screenshotEditor.running = true }
        ActionRow { label: "Codex"; description: root.available.codex === true ? "Open Codex CLI" : "Codex is not installed"; icon: "smart_toy"; buttonText: "Open"; actionEnabled: root.available.codex === true && !root.backend.busy; onTriggered: root.backend.runAction("tools", "ai_codex", {}) }
        ActionRow { label: "Claude"; description: root.available.claude === true ? "Open Claude CLI" : "Claude is not installed"; icon: "smart_toy"; buttonText: "Open"; actionEnabled: root.available.claude === true && !root.backend.busy; onTriggered: root.backend.runAction("tools", "ai_claude", {}) }
        ActionRow { last: true; label: "Gemini"; description: root.available.gemini === true ? "Open Gemini CLI" : "Gemini is not installed"; icon: "smart_toy"; buttonText: "Open"; actionEnabled: root.available.gemini === true && !root.backend.busy; onTriggered: root.backend.runAction("tools", "ai_gemini", {}) }

        OutputCard { backend: root.backend; moduleName: "tools" }
        FolderDialog { id: sourcePicker; title: "Choose PNG frame folder"; onAccepted: { source.text = decodeURIComponent(selectedFolder.toString().replace("file://", "")); root.backend.setFormValue("align", "source", source.text); } }
    }

    Component.onCompleted: pageActivated()
}
