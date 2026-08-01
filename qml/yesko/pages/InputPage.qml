import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Input"
    property int tab: 0
    property var selectedHotkey: null
    readonly property var data: backend.moduleData("hotkeys")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        TabBar {
            Layout.fillWidth: true
            currentIndex: root.tab
            onCurrentIndexChanged: root.tab = currentIndex
            TabButton { text: "Hotkeys" }
            TabButton { text: "Touchpad" }
        }
        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.tab === 0
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.medium
                StyledText { text: "Hotkeys"; font: Tokens.font.title.medium }
                VerticalFadeFlickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentHeight: hotkeyGrid.implicitHeight
                    GridLayout {
                        id: hotkeyGrid
                        width: parent.width
                        columns: width > 900 ? 5 : width > 560 ? 3 : 2
                        rowSpacing: Tokens.spacing.small
                        columnSpacing: Tokens.spacing.small
                        Repeater {
                            model: root.data.snippets ?? []
                            delegate: StyledRect {
                                required property var modelData
                                Layout.fillWidth: true
                                implicitHeight: 64
                                radius: Tokens.rounding.medium
                                color: root.selectedHotkey === modelData ? Colours.palette.m3secondaryContainer : Colours.palette.m3surfaceContainerHigh
                                StateLayer { anchors.fill: parent; onClicked: root.selectedHotkey = modelData }
                                ColumnLayout { anchors.fill: parent; anchors.margins: Tokens.padding.small; StyledText { text: "Alt+" + modelData.key; font: Tokens.font.label.large }; StyledText { text: modelData.text; elide: Text.ElideRight; color: Colours.palette.m3onSurfaceVariant; Layout.fillWidth: true } }
                            }
                        }
                    }
                }
                StyledRect {
                    visible: root.selectedHotkey !== null
                    Layout.fillWidth: true
                    radius: Tokens.rounding.large
                    color: Colours.palette.m3surfaceContainerHigh
                    implicitHeight: detail.implicitHeight + Tokens.padding.large * 2
                    ColumnLayout { id: detail; anchors.fill: parent; anchors.margins: Tokens.padding.large; StyledText { text: root.selectedHotkey ? "Alt+" + root.selectedHotkey.key : ""; font: Tokens.font.title.small }; StyledText { text: root.selectedHotkey?.text ?? ""; Layout.fillWidth: true; wrapMode: Text.Wrap }; RowLayout { TextButton { text: "Edit"; type: TextButton.Tonal }; TextButton { text: "Disable"; type: TextButton.Text }; TextButton { text: "Delete"; type: TextButton.Text; onClicked: backend.requestConfirmation("hotkeys", "snippet_delete", { id: root.selectedHotkey.id }, false, "Delete hotkey?", "The selected shortcut will be removed.", "One hotkey snippet.", "Recreate it with Save.") } } }
                }
            }
        }
        Loader {
            Layout.fillWidth: true
            Layout.fillHeight: true
            active: root.tab === 1
            sourceComponent: RowLayout {
                spacing: Tokens.spacing.large
                ColumnLayout { Layout.fillWidth: true; Layout.preferredWidth: 0.42; SectionHeader { first: true; text: "Pointer" }; InfoRow { label: "Profile"; icon: "tune"; value: backend.formValue("pointer", "profile", "adaptive") }; SectionHeader { text: "Scroll" }; InfoRow { label: "Speed"; icon: "swap_vert"; value: backend.formValue("pointer", "scroll_factor", "0.30") + "×" }; TextButton { text: "Calibrate"; type: TextButton.Filled; enabled: !backend.busy; onClicked: backend.runAction("touchpad", "calibrate", {}) } }
                StyledRect { Layout.fillWidth: true; Layout.fillHeight: true; Layout.preferredWidth: 0.58; radius: Tokens.rounding.large; color: Colours.palette.m3surfaceContainerHigh; ColumnLayout { anchors.fill: parent; anchors.margins: Tokens.padding.large; PointerCurve { backend: backend; enabled: !backend.busy }; ScrollCurve { backend: backend; enabled: !backend.busy } } }
            }
        }
    }
    Component.onCompleted: backend.refreshStatus("hotkeys")
}
