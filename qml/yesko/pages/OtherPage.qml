import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia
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
        spacing: Tokens.spacing.extraSmall / 2

        Process {
            id: regionEditor
            command: ["caelestia", "screenshot", "-r", "-f"]
        }

        SectionHeader { first: true; text: "Screenshot editor" }

        ActionRow {
            first: true
            last: true
            label: "Screenshot editor"
            description: "Select a frozen region and open Y/editor"
            icon: "edit"
            buttonText: "Open"
            actionEnabled: !regionEditor.running
            onTriggered: regionEditor.running = true
        }

        SectionHeader { text: "Available tools" }
        InfoRow { first: true; label: "Freehand and line"; subtext: "Pen or straight-line annotations"; icon: "draw"; value: "Built in" }
        InfoRow { label: "Shapes"; subtext: "Rectangle and circle callouts"; icon: "shapes"; value: "Built in" }
        InfoRow { label: "Text and blur"; subtext: "Labels and sensitive-area blur"; icon: "text_fields"; value: "Built in" }
        InfoRow { last: true; label: "Copy or save"; subtext: "Clipboard and file output"; icon: "save"; value: "Built in" }

        SectionHeader { text: "Shortcut" }
        InfoRow { first: true; last: true; label: "Open region editor"; subtext: "Available from anywhere"; icon: "keyboard"; value: "Super+Shift+E" }
    }
}
