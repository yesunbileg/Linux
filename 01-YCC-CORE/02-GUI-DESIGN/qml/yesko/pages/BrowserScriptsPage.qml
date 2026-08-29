pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.services

PageBase {
    id: root

    required property var backend
    title: "Browser Scripts"
    property int restoreFocusIndex: -1
    property string loadError: ""
    property var scriptCards: BrowserScriptCatalog.defaults.slice()

    function loadScripts(raw: string): void {
        try {
            root.scriptCards = BrowserScriptCatalog.normalized(JSON.parse(raw || "[]"));
            root.loadError = "";
        } catch (error) {
            root.scriptCards = BrowserScriptCatalog.defaults.slice();
            root.loadError = "Saved Browser Scripts text could not be read; defaults are shown.";
        }
    }

    function openScript(index: int): void {
        if (index < 0 || index >= root.scriptCards.length)
            return;
        root.restoreFocusIndex = index;
        root.nState.openSubPage(index + 1);
    }

    function pageActivated(): void {
        if (scriptsFile.loaded && scriptsFile.text().length)
            root.loadScripts(scriptsFile.text());
        if (root.restoreFocusIndex >= 0)
            Qt.callLater(() => scriptRepeater.itemAt(root.restoreFocusIndex)?.forceActiveFocus());
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            visible: false
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            Layout.preferredHeight: 0
            Layout.minimumHeight: 0

            FileView {
                id: scriptsFile
                path: BrowserScriptCatalog.dataPath
                preload: true
                atomicWrites: true
                blockWrites: true
                watchChanges: true
                printErrors: false
                onLoaded: root.loadScripts(text())
                onLoadFailed: root.loadScripts("[]")
                onFileChanged: root.loadScripts(text())
                onSaveFailed: root.loadError = "Browser Scripts text could not be saved."
            }
        }

        SectionHeader { first: true; text: "Browser scripts" }

        StyledText {
            visible: root.loadError.length > 0
            Layout.fillWidth: true
            text: root.loadError
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }

        Repeater {
            id: scriptRepeater
            model: root.scriptCards
            delegate: ConnectedRect {
                id: scriptRow
                required property var modelData
                required property int index
                Layout.fillWidth: true
                implicitHeight: rowLayout.implicitHeight + Tokens.padding.medium * 2
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: scriptRow.modelData.title
                Accessible.description: scriptRow.modelData.trigger + ". " + scriptRow.modelData.summary
                Keys.onReturnPressed: root.openScript(scriptRow.index)
                Keys.onSpacePressed: root.openScript(scriptRow.index)

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: scriptRow.activeFocus ? 2 : 0
                    border.color: Colours.palette.m3primary
                    radius: Tokens.rounding.medium
                }
                StateLayer { anchors.fill: parent; onClicked: root.openScript(scriptRow.index) }

                RowLayout {
                    id: rowLayout
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased

                    MaterialIcon { text: scriptRow.modelData.icon; color: Colours.palette.m3onSurfaceVariant }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            text: scriptRow.modelData.title
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: scriptRow.modelData.trigger + " · " + scriptRow.modelData.summary
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }
                    MaterialIcon { text: "chevron_right"; color: Colours.palette.m3onSurfaceVariant }
                }
            }
        }
    }

    Component.onCompleted: pageActivated()
}
