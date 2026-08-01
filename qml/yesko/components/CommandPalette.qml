import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.modules.yesko.design

Item {
    id: root
    property bool open: false
    property var commands: []
    property string query: ""
    property var previousFocusItem: null
    signal dismissed
    signal commandChosen(var command)

    anchors.fill: parent
    visible: opacity > 0
    opacity: open ? 1 : 0
    z: 100
    focus: open
    Keys.onEscapePressed: root.dismissed()
    Keys.onTabPressed: event => { root.focusNext(false); event.accepted = true; }
    Keys.onBacktabPressed: event => { root.focusNext(true); event.accepted = true; }
    Accessible.role: Accessible.Pane
    Accessible.name: "Command search"

    readonly property var filteredCommands: commands.filter(command => {
        const needle = query.trim().toLowerCase();
        if (!needle.length) return true;
        const searchable = [command.label, command.description, command.keywords, command.page].join(" ").toLowerCase();
        return searchable.includes(needle);
    })

    function focusNext(backwards: bool): void {
        const controls = [searchInput, list];
        let index = controls.indexOf(root.Window.window?.activeFocusItem);
        if (index < 0) index = backwards ? 0 : -1;
        index = (index + (backwards ? -1 : 1) + controls.length) % controls.length;
        controls[index].forceActiveFocus();
    }

    function choose(command: var): void {
        commandChosen(command);
    }

    Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.42); TapHandler { onTapped: root.dismissed() } }

    GlassPanel {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.12
        width: Math.min(parent.width - 40, 620)
        height: Math.min(520, searchBox.height + list.contentHeight + DesignMetrics.space48)
        depthLevel: 3
        contentPadding: DesignMetrics.space16
        TapHandler { onTapped: eventPoint => eventPoint.accepted = true }

        ColumnLayout {
            anchors.fill: parent
            spacing: DesignMetrics.space12
            Rectangle {
                id: searchBox
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                radius: DesignMetrics.radiusInput
                color: ThemeRoles.surfaceLow
                border.width: searchInput.activeFocus ? 2 : 1
                border.color: searchInput.activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                TextInput { id: searchInput; anchors.fill: parent; anchors.margins: DesignMetrics.space12; text: root.query; onTextChanged: root.query = text; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; activeFocusOnTab: true; Accessible.role: Accessible.EditableText; Accessible.name: "Search commands"; Keys.onDownPressed: list.forceActiveFocus(); Keys.onReturnPressed: if (root.filteredCommands.length) root.choose(root.filteredCommands[0]) }
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.filteredCommands
                spacing: DesignMetrics.space4
                currentIndex: 0
                activeFocusOnTab: true
                delegate: VisualActionButton {
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.label
                    icon: modelData.icon ?? "search"
                    kind: "text"
                    accessibleDescription: modelData.description ?? ""
                    onClicked: root.choose(modelData)
                }
                Keys.onUpPressed: decrementCurrentIndex()
                Keys.onDownPressed: incrementCurrentIndex()
                Keys.onReturnPressed: if (currentIndex >= 0 && currentIndex < root.filteredCommands.length) root.choose(root.filteredCommands[currentIndex])
                Keys.onEnterPressed: if (currentIndex >= 0 && currentIndex < root.filteredCommands.length) root.choose(root.filteredCommands[currentIndex])
            }
        }
    }

    onOpenChanged: {
        if (open) {
            previousFocusItem = root.Window.window?.activeFocusItem ?? null;
            query = "";
            searchInput.text = "";
            Qt.callLater(searchInput.forceActiveFocus);
        } else {
            const target = previousFocusItem;
            previousFocusItem = null;
            if (target && typeof target.forceActiveFocus === "function")
                Qt.callLater(target.forceActiveFocus);
        }
    }
    Behavior on opacity { NumberAnimation { duration: MotionTokens.duration(MotionTokens.dialogMinimum); easing.type: MotionTokens.easingStandard } }
}
