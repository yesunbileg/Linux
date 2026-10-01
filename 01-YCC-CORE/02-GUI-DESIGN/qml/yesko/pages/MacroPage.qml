pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Macros"
    property int restoreFocusIndex: -1
    readonly property var macros: backend.moduleData("macros")
    readonly property var macroSlots: macros.slots ?? []

    function pageActivated(): void {
        backend.refreshStatus("macros");
        if (restoreFocusIndex >= 0)
            Qt.callLater(() => macroRepeater.itemAt(restoreFocusIndex)?.forceActiveFocus());
    }

    function openMacro(item: var, index: int): void {
        restoreFocusIndex = index;
        backend.setFormValue("macros", "slot", String(item.slot));
        backend.setFormValue("macros", "name", String(item.name ?? ("Macro " + item.slot)));
        backend.setFormValue("macros", "saved", item.saved === true ? "true" : "false");
        backend.setFormValue("macros", "event_count", String(item.event_count ?? 0));
        backend.setFormValue("macros", "duration_us", String(item.duration_us ?? 0));
        backend.setFormValue("macros", "numpad", String(item.numpad ?? ""));
        nState.openSubPage(1);
    }

    function macroDuration(durationUs: var): string {
        const seconds = Number(durationUs ?? 0) / 1000000;
        return seconds < 0.01 ? "0s" : seconds.toFixed(seconds < 10 ? 2 : 1) + "s";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            Layout.bottomMargin: Tokens.spacing.small
            StyledText { Layout.fillWidth: true; text: "Action macros"; font: Tokens.font.title.small }
            StyledText { text: "Alt+Num · user assigned"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.bottomMargin: Tokens.spacing.medium
            text: "Record keyboard timing, sampled mouse/touchpad cursor paths, click points, and semantic gestures. Scroll is ignored."
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        CollectionStateContainer {
            Layout.fillWidth: true
            state: root.backend.statusModule === "macros" && root.macroSlots.length === 0
                ? CollectionStateContainer.Loading
                : root.macroSlots.length === 0 ? CollectionStateContainer.Empty : CollectionStateContainer.Ready
            emptyTitle: "Macro slots unavailable"
            emptyText: "Refresh this page or check the macro recorder backend."

            ColumnLayout {
                width: parent.width
                spacing: Tokens.spacing.extraSmall / 2
                Repeater {
                    id: macroRepeater
                    model: root.macroSlots
                    delegate: ConnectedRect {
                        id: macroRow
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: macroLayout.implicitHeight + Tokens.padding.medium * 2
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: String(modelData.shortcut) + " " + String(modelData.name)
                        Accessible.description: modelData.saved === true ? "Edit recorded action macro" : "Record this empty action macro slot"
                        Keys.onReturnPressed: root.openMacro(modelData, index)
                        Keys.onSpacePressed: root.openMacro(modelData, index)
                        Rectangle {
                            anchors.fill: parent
                            color: "transparent"
                            border.width: macroRow.activeFocus ? 2 : 0
                            border.color: Colours.palette.m3primary
                            radius: Tokens.rounding.medium
                        }
                        StateLayer { anchors.fill: parent; onClicked: root.openMacro(macroRow.modelData, macroRow.index) }
                        RowLayout {
                            id: macroLayout
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.medium
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            MaterialIcon {
                                text: macroRow.modelData.saved === true ? "automation" : "radio_button_unchecked"
                                color: Colours.palette.m3onSurfaceVariant
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0
                                StyledText {
                                    Layout.fillWidth: true
                                    text: String(macroRow.modelData.name)
                                    font: Tokens.font.body.small
                                    elide: Text.ElideRight
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    text: macroRow.modelData.saved === true
                                        ? String(macroRow.modelData.shortcut) + " · " + macroRow.modelData.event_count + " events · " + root.macroDuration(macroRow.modelData.duration_us)
                                        : String(macroRow.modelData.shortcut) + " · Empty"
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
        }

        OutputCard { backend: root.backend; moduleName: "macros" }
    }

    Component.onCompleted: pageActivated()
}
