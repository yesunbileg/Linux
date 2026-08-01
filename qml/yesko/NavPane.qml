pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.nexus as NexusModule
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root
    required property NexusModule.NexusState nState
    required property var backend
    property bool compact: width <= DesignMetrics.sidebarRailWidth + DesignMetrics.space8

    function pageStatus(page: var): string {
        if (backend.busy && backend.operationOwnerPage === page.pageId)
            return "active";
        const data = backend.moduleData(page.module);
        const state = String(data?.state ?? data?.health ?? "").toLowerCase();
        if (["error", "fail", "failed"].includes(state))
            return "error";
        if (["warning", "warn", "degraded"].includes(state))
            return "warning";
        return "neutral";
    }

    function focusPage(index: int): void {
        const bounded = Math.max(0, Math.min(PageRegistry.pages.length - 1, index));
        nState.currentPageIdx = bounded;
        const item = list.itemAtIndex(bounded);
        if (item)
            item.forceActiveFocus();
        list.positionViewAtIndex(bounded, ListView.Contain);
    }

    GlassPanel {
        anchors.fill: parent
        depthLevel: 1
        contentPadding: DesignMetrics.space12
        panelRadius: DesignMetrics.radiusMainPanel

        ColumnLayout {
            anchors.fill: parent
            spacing: DesignMetrics.space12

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                MaterialIcon {
                    x: root.compact ? (parent.width - width) / 2 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    text: "hub"
                    color: ThemeRoles.accent
                    fontStyle: Tokens.font.icon.medium
                }
                Text {
                    visible: !root.compact
                    anchors.left: parent.left
                    anchors.leftMargin: 42
                    anchors.verticalCenter: parent.verticalCenter
                    text: "YESKO"
                    color: ThemeRoles.textPrimary
                    font.pixelSize: DesignMetrics.cardTitleText
                    font.weight: Font.Bold
                }
            }

            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                model: PageRegistry.pages
                spacing: DesignMetrics.space6
                currentIndex: root.nState.currentPageIdx
                clip: false
                keyNavigationEnabled: false
                activeFocusOnTab: true
                Accessible.role: Accessible.PageTabList
                Accessible.name: "YESKO pages"

                delegate: Item {
                    id: item
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 52
                    activeFocusOnTab: true
                    readonly property bool selected: index === root.nState.currentPageIdx
                    readonly property string status: root.pageStatus(modelData)
                    transform: Translate { y: item.selected ? -2 : 0 }

                    Accessible.role: Accessible.PageTab
                    Accessible.name: modelData.label
                    Accessible.description: modelData.description
                    Accessible.selected: selected
                    Accessible.focusable: true
                    Accessible.onPressAction: item.activate()

                    function activate(): void {
                        root.nState.currentPageIdx = index;
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: DesignMetrics.radiusControl
                        color: item.selected ? ThemeRoles.accentContainer
                                             : hover.hovered ? ThemeRoles.surfaceHighest
                                                             : "transparent"
                        border.width: item.activeFocus ? 2 : item.selected ? 1 : 0
                        border.color: item.activeFocus || item.selected ? ThemeRoles.accent : "transparent"
                    }
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -DesignMetrics.space4
                        radius: DesignMetrics.radiusSmallCard
                        color: item.selected ? ThemeRoles.selectedGlow : "transparent"
                        z: -1
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: root.compact ? 10 : 14
                        anchors.rightMargin: root.compact ? 10 : 14
                        spacing: 12

                        Item {
                            Layout.preferredWidth: 36
                            Layout.preferredHeight: 36
                            Layout.alignment: Qt.AlignVCenter
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: item.selected ? ThemeRoles.accent : ThemeRoles.surfaceHigh
                            }
                            MaterialIcon {
                                anchors.centerIn: parent
                                text: item.modelData.icon
                                color: item.selected ? ThemeRoles.onAccent : ThemeRoles.textSecondary
                                fontStyle: Tokens.font.icon.medium
                                fill: item.selected ? 1 : 0
                            }
                            Rectangle {
                                width: 8; height: 8; radius: 4
                                anchors.right: parent.right
                                anchors.top: parent.top
                                color: item.status === "active" ? ThemeRoles.accent
                                     : item.status === "warning" ? ThemeRoles.warning
                                     : item.status === "error" ? ThemeRoles.error
                                     : "transparent"
                                visible: item.status !== "neutral"
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            visible: !root.compact
                            text: item.modelData.label
                            color: item.selected ? ThemeRoles.onAccentContainer : ThemeRoles.textPrimary
                            font.pixelSize: DesignMetrics.bodyText
                            font.weight: item.selected ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                    }

                    HoverHandler { id: hover }
                    TapHandler { onTapped: item.activate() }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                            item.activate();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Up) {
                            root.focusPage(index - 1);
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Down) {
                            root.focusPage(index + 1);
                            event.accepted = true;
                        }
                    }

                    Tooltip {
                        requested: root.compact && (hover.hovered || item.activeFocus)
                        text: item.modelData.label
                        x: item.width + DesignMetrics.space8
                        anchors.verticalCenter: parent.verticalCenter
                    }

                }

                Keys.onUpPressed: root.focusPage(currentIndex - 1)
                Keys.onDownPressed: root.focusPage(currentIndex + 1)
                Keys.onReturnPressed: root.focusPage(currentIndex)
                Keys.onSpacePressed: root.focusPage(currentIndex)
            }
        }
    }

    Connections {
        target: root.nState
        function onCurrentPageIdxChanged(): void {
            list.currentIndex = root.nState.currentPageIdx;
            list.positionViewAtIndex(list.currentIndex, ListView.Contain);
        }
    }
}
