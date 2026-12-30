pragma ComponentBehavior: Bound

import QtQuick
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
    title: "Combo"
    isSubPage: true
    readonly property string slot: backend.formValue("macros", "slot", "0")
    readonly property bool saved: backend.formValue("macros", "saved", "false") === "true"
    Keys.onEscapePressed: event => { if (!backend.busy) nState.closeSubPage(); event.accepted = true; }
    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.medium
        SectionHeader { first: true; text: "Alt+Caps+" + root.slot }
        StyledText {
            Layout.fillWidth: true
            text: root.backend.formValue("macros", "name", "Combo " + root.slot)
            font: Tokens.font.title.small
        }
        StyledText {
            Layout.fillWidth: true
            text: root.saved ? "Saved combo" : "Empty slot"
            color: Colours.palette.m3outline
            font: Tokens.font.body.small
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.backend.formValue("macros", "error", "").length > 0
            text: root.backend.formValue("macros", "error", "")
            color: Colours.palette.m3error
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.fillWidth: true
            TextButton { text: "Back"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: root.nState.closeSubPage() }
            Item { Layout.fillWidth: true }
            TextButton {
                text: "Run"
                type: TextButton.Filled
                enabled: root.saved && !root.backend.busy
                onClicked: root.backend.runAction("macros", "play", {slot: root.slot})
            }
        }
        OutputCard { backend: root.backend; moduleName: "macros" }
    }
}
