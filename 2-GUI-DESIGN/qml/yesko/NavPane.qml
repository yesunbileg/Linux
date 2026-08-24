pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Quickshell.Io
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus as NexusModule

ColumnLayout {
    id: root
    required property NexusModule.NexusState nState
    required property var backend
    spacing: Tokens.spacing.large
    readonly property bool searching: search.text.trim().length > 0

    function focusSearch(): void { search.forceActiveFocus(); }

    function selectPage(index: int): void {
        if (index < 0 || index >= PageRegistry.pages.length || index === nState.currentPageIdx)
            return;

        nState.currentPageIdx = index;
        tabSelectSound.running = true;
    }

    Process {
        id: tabSelectSound
        command: ["pw-play", "/usr/share/sounds/freedesktop/stereo/audio-volume-change.oga"]
    }

    Shortcut { sequence: "Ctrl+K"; onActivated: root.focusSearch() }
    Shortcut { sequence: "Ctrl+R"; onActivated: root.backend.refreshSnapshot() }

    SearchBar {
        id: search
        Layout.fillWidth: true
        placeholderText: "Search pages and actions"
        font: Tokens.font.body.large
        bg.color: Colours.tPalette.m3surfaceContainerLowest
        bg.border.color: Colours.palette.m3outlineVariant
        searchIcon.fontStyle: Tokens.font.icon.medium
        searchIcon.anchors.leftMargin: Tokens.padding.largeIncreased
        clearIcon.font: Tokens.font.icon.medium
        clearIcon.padding: Tokens.padding.extraSmall
        Keys.onEscapePressed: event => {
            if (search.text.length) search.text = "";
            event.accepted = true;
        }
    }

    VerticalFadeFlickable {
        Layout.fillWidth: true
        Layout.fillHeight: true
        topMargin: Tokens.padding.large
        bottomMargin: Tokens.padding.large
        contentHeight: list.implicitHeight

        ColumnLayout {
            id: list
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: PageRegistry.pages

                StyledRect {
                    id: item
                    required property var modelData
                    required property int index
                    readonly property bool matches: !search.text.length || (modelData.label + " " + modelData.description).toLowerCase().includes(search.text.toLowerCase())
                    readonly property bool selected: index === root.nState.currentPageIdx
                    readonly property bool categoryStart: index === 0 || PageRegistry.pages[index - 1].category !== modelData.category
                    readonly property bool categoryEnd: index === PageRegistry.pages.length - 1 || PageRegistry.pages[index + 1].category !== modelData.category

                    visible: matches
                    activeFocusOnTab: true
                    Keys.onReturnPressed: root.selectPage(item.index)
                    Keys.onSpacePressed: root.selectPage(item.index)
                    Keys.onUpPressed: if (index > 0) root.selectPage(index - 1)
                    Keys.onDownPressed: if (index < PageRegistry.pages.length - 1) root.selectPage(index + 1)
                    Layout.fillWidth: true
                    Layout.topMargin: index !== 0 && categoryStart ? Tokens.spacing.medium : 0
                    implicitHeight: visible ? row.implicitHeight + Tokens.padding.large * 2 : 0
                    color: selected ? Colours.palette.m3secondaryContainer : Colours.layer(Colours.palette.m3surfaceContainerHigh, 2)
                    border.width: activeFocus ? 2 : 0
                    border.color: Colours.palette.m3primary
                    topLeftRadius: selected ? Tokens.rounding.extraLargeIncreased : categoryStart ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: selected ? Tokens.rounding.extraLargeIncreased : categoryEnd ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                    bottomRightRadius: bottomLeftRadius

                    StateLayer {
                        anchors.fill: parent
                        topLeftRadius: parent.topLeftRadius
                        topRightRadius: parent.topRightRadius
                        bottomLeftRadius: parent.bottomLeftRadius
                        bottomRightRadius: parent.bottomRightRadius
                        onClicked: root.selectPage(item.index)
                    }

                    RowLayout {
                        id: row
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.medium

                        StyledRect {
                            Layout.fillHeight: true
                            implicitWidth: height
                            radius: Tokens.rounding.full
                            color: item.selected ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer
                            MaterialIcon {
                                anchors.centerIn: parent
                                text: item.modelData.icon
                                color: item.selected ? Colours.palette.m3onPrimary : Colours.palette.m3onSecondaryContainer
                                fontStyle: Tokens.font.icon.medium
                                fill: 1
                            }
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            StyledText { Layout.fillWidth: true; text: item.modelData.label; font: Tokens.font.body.medium; elide: Text.ElideRight }
                            StyledText { Layout.fillWidth: true; text: item.modelData.description; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small; elide: Text.ElideRight }
                        }
                    }

                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.label
                    Accessible.description: modelData.description

                    Behavior on color { CAnim {} }
                }
            }

            Repeater {
                model: PageRegistry.commands

                StyledRect {
                    id: commandItem
                    required property var modelData
                    readonly property bool matches: search.text.length > 0 && (modelData.label + " " + modelData.description + " " + modelData.keywords).toLowerCase().includes(search.text.toLowerCase())
                    visible: matches
                    Layout.fillWidth: true
                    implicitHeight: visible ? actionRow.implicitHeight + Tokens.padding.medium * 2 : 0
                    color: Colours.layer(Colours.palette.m3surfaceContainerHigh, 1)
                    radius: Tokens.rounding.medium
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.label
                    Accessible.description: modelData.description
                    Keys.onReturnPressed: root.selectPage(PageRegistry.indexFor(modelData.pageId))
                    Keys.onSpacePressed: root.selectPage(PageRegistry.indexFor(modelData.pageId))

                    StateLayer {
                        anchors.fill: parent
                        onClicked: root.selectPage(PageRegistry.indexFor(modelData.pageId))
                    }

                    RowLayout {
                        id: actionRow
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.medium
                        MaterialIcon { text: "arrow_forward"; color: Colours.palette.m3primary }
                        ColumnLayout {
                            Layout.fillWidth: true
                            StyledText { Layout.fillWidth: true; text: modelData.label; elide: Text.ElideRight }
                            StyledText { Layout.fillWidth: true; text: modelData.description; color: Colours.palette.m3onSurfaceVariant; elide: Text.ElideRight }
                        }
                    }
                }
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.searching && !PageRegistry.pages.some(page => (page.label + " " + page.description).toLowerCase().includes(search.text.toLowerCase()))
                    && !PageRegistry.commands.some(command => (command.label + " " + command.description + " " + command.keywords).toLowerCase().includes(search.text.toLowerCase()))
                text: "No pages or actions found"
                horizontalAlignment: Text.AlignHCenter
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                Layout.topMargin: Tokens.spacing.large
            }
        }
    }
}
