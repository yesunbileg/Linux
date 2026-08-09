import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Screen to Text"
    readonly property var tools: backend.moduleData("tools")
    readonly property bool available: tools.tools?.screen_to_text === true

    function pageActivated(): void { backend.refreshStatus("tools"); }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Screen to Text" }
        InfoRow {
            first: true
            last: true
            label: root.available ? "Ready" : "Unavailable"
            subtext: root.available ? "Select a region and copy recognized text" : "Install screen-to-text to use OCR"
            icon: root.available ? "check_circle" : "warning"
            iconColour: root.available ? Colours.palette.m3primary : Colours.palette.m3error
            value: root.available ? "eng + mon" : "Unavailable"
        }
        ActionRow {
            visible: root.available
            first: true
            last: true
            label: "Capture selected area"
            description: "Recognize English and Mongolian text and copy it"
            icon: "text_snippet"
            buttonText: "Select area"
            primary: true
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runAction("tools", "screen_to_text", {})
        }
        OutputCard { backend: root.backend; moduleName: "tools"; successText: "Screen to Text capture started" }
    }

    Component.onCompleted: pageActivated()
}
