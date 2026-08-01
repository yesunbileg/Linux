import QtQuick
import QtQuick.Layouts
import QtQuick.Dialogs
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Tools"
    readonly property var data: backend.moduleData("tools")
    property string sourceFolder: ""

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        StyledRect {
            Layout.fillWidth: true
            Layout.fillHeight: true
            implicitHeight: 260
            radius: Tokens.rounding.extraLarge
            color: Colours.palette.m3surfaceContainerHigh
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Tokens.spacing.small
                MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: "align_horizontal_center"; color: Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge }
                StyledText { Layout.alignment: Qt.AlignHCenter; text: "Zugeer Align"; font: Tokens.font.title.large }
                StyledText { Layout.alignment: Qt.AlignHCenter; text: sourceFolder ? "PNG frames ready" : "Choose a frame folder"; color: Colours.palette.m3onSurfaceVariant }
                TextButton { Layout.alignment: Qt.AlignHCenter; text: "Choose folder"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: folder.open() }
            }
        }
        GridLayout {
            Layout.fillWidth: true
            columns: width > 720 ? 4 : 2
            columnSpacing: Tokens.spacing.small
            rowSpacing: Tokens.spacing.small
            Repeater {
                model: [{ name: "Syncthing", icon: "sync", action: "syncthing" }, { name: "Codex", icon: "terminal", action: "ai_codex" }, { name: "Claude", icon: "terminal", action: "ai_claude" }, { name: "Gemini", icon: "terminal", action: "ai_gemini" }]
                delegate: StyledRect {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 84
                    radius: Tokens.rounding.medium
                    color: Colours.palette.m3surfaceContainerHigh
                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.small
                        MaterialIcon { text: modelData.icon; color: Colours.palette.m3primary }
                        StyledText { text: modelData.name; Layout.fillWidth: true }
                        StateLayer { anchors.fill: parent; onClicked: backend.runAction("tools", modelData.action, {}) }
                    }
                }
            }
        }
        TextButton { text: "Run align"; type: TextButton.Filled; enabled: sourceFolder.length > 0 && !backend.busy; onClicked: backend.runTask("tools", "align", { source: sourceFolder, anchor: "center" }) }
        OutputCard { backend: backend; moduleName: "tools" }
        FolderDialog { id: folder; title: "Choose PNG frame folder"; onAccepted: root.sourceFolder = decodeURIComponent(selectedFolder.toString().replace("file://", "")) }
    }
    Component.onCompleted: backend.refreshStatus("tools")
}
