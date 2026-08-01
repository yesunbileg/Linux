import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Other"

    // Keep the editor owned by Caelestia/Swappy.  This page is a discoverable
    // launcher and a small reference for the tools available after Super+Shift+E.
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.small

        Process {
            id: regionEditor
            command: ["caelestia", "screenshot", "-r", "-f"]
        }

        SectionHeader { first: true; text: "Screenshot editor" }

        StyledRect {
            Layout.fillWidth: true
            implicitHeight: editorColumn.implicitHeight + Tokens.padding.large * 2
            radius: Tokens.rounding.large
            color: Colours.palette.m3surfaceContainerHigh

            ColumnLayout {
                id: editorColumn
                anchors.fill: parent
                anchors.margins: Tokens.padding.large
                spacing: Tokens.spacing.small

                RowLayout {
                    Layout.fillWidth: true
                    MaterialIcon { text: "edit"; color: Colours.palette.m3primary; fontStyle: Tokens.font.icon.large }
                    ColumnLayout {
                        Layout.fillWidth: true
                        StyledText { text: "Annotate a selected screenshot"; font: Tokens.font.body.large }
                        StyledText { text: "Super+Shift+E opens the frozen region editor."; color: Colours.palette.m3onSurfaceVariant; wrapMode: Text.Wrap; Layout.fillWidth: true }
                    }
                    TextButton {
                        text: "Open editor"
                        type: TextButton.Filled
                        enabled: !regionEditor.running
                        onClicked: regionEditor.running = true
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    text: "Use the editor toolbar to draw, add text, outline rectangles or circles, blur sensitive areas, undo, copy, and save."
                    color: Colours.palette.m3onSurfaceVariant
                    wrapMode: Text.Wrap
                }
            }
        }

        SectionHeader { text: "Available tools" }
        ActionRow { first: true; label: "Freehand and line"; description: "Mark up a screenshot with a pen or straight line"; icon: "draw"; buttonText: "Super+Shift+E"; actionEnabled: false }
        ActionRow { label: "Shapes"; description: "Add rectangle or circle callouts"; icon: "shapes"; buttonText: "Built in"; actionEnabled: false }
        ActionRow { label: "Text and blur"; description: "Label an area or hide sensitive information"; icon: "text_fields"; buttonText: "Built in"; actionEnabled: false }
        ActionRow { last: true; label: "Copy or save"; description: "Send the edited image to the clipboard or save it"; icon: "save"; buttonText: "Built in"; actionEnabled: false }
    }
}
