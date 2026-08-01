import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    property var snippets: []
    property bool shortcutsEnabled: true
    property string selectedId: ""
    property bool reducedMotion: MotionTokens.reducedMotion
    signal snippetSelected(var snippet)
    signal snippetEditRequested(var snippet)
    signal snippetDeleteRequested(var snippet)
    signal addRequested

    readonly property real deckWidth: DesignMetrics.responsiveValue(560, 700, 820, width, height)
    readonly property real deckHeight: DesignMetrics.responsiveValue(270, 320, 360, width, height)
    readonly property real keySize: DesignMetrics.responsiveValue(44, 52, 60, width, height)
    readonly property int visibleSnippetCount: Math.min(snippets.length, 8)

    implicitWidth: deckWidth
    implicitHeight: deckHeight
    opacity: shortcutsEnabled ? 1 : 0.55

    function focusIndex(index: int): void {
        const count = keyRepeater.count;
        if (!count)
            return;
        const bounded = (index + count) % count;
        const item = keyRepeater.itemAt(bounded);
        if (item)
            item.forceActiveFocus();
    }

    Image { anchors.fill: parent; source: Qt.resolvedUrl("../assets/svg/input/input_keyboard_deck_back.svg"); fillMode: Image.PreserveAspectFit; smooth: true }
    Image { anchors.fill: parent; source: Qt.resolvedUrl("../assets/svg/input/input_keyboard_deck_surface.svg"); fillMode: Image.PreserveAspectFit; smooth: true }
    Image { anchors.fill: parent; source: Qt.resolvedUrl("../assets/svg/input/input_keyboard_deck_highlight.svg"); fillMode: Image.PreserveAspectFit; smooth: true }

    ColumnLayout {
        anchors.centerIn: parent
        width: Math.min(parent.width - DesignMetrics.space48 * 2, root.keySize * 5 + DesignMetrics.space8 * 4)
        spacing: DesignMetrics.space16

        RowLayout {
            Layout.alignment: Qt.AlignHCenter
            spacing: DesignMetrics.space8
            Rectangle {
                Layout.preferredWidth: DesignMetrics.responsiveValue(72, 84, 96, root.width, root.height)
                Layout.preferredHeight: root.keySize
                radius: DesignMetrics.radiusSmall
                color: ThemeRoles.accentContainer
                border.width: 1
                border.color: ThemeRoles.accent
                MaterialIcon { anchors.left: parent.left; anchors.leftMargin: DesignMetrics.space12; anchors.verticalCenter: parent.verticalCenter; text: "keyboard_option_key"; color: ThemeRoles.onAccentContainer; fontStyle: Tokens.font.icon.medium }
                Text { anchors.right: parent.right; anchors.rightMargin: DesignMetrics.space12; anchors.verticalCenter: parent.verticalCenter; text: "Alt"; color: ThemeRoles.onAccentContainer; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold }
            }
            MaterialIcon { text: "add"; color: ThemeRoles.textSecondary; fontStyle: Tokens.font.icon.medium }
            Text { text: root.shortcutsEnabled ? "Text shortcuts" : "Shortcuts off"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
        }

        GridLayout {
            Layout.alignment: Qt.AlignHCenter
            columns: 5
            columnSpacing: DesignMetrics.space8
            rowSpacing: DesignMetrics.space8

            Repeater {
                id: keyRepeater
                model: root.visibleSnippetCount + 1
                delegate: Item {
                    id: keyItem
                    required property int index
                    readonly property bool isAdd: index === root.visibleSnippetCount
                    readonly property var snippet: isAdd ? null : root.snippets[index]
                    readonly property bool selected: !isAdd && String(snippet?.id ?? "") === root.selectedId
                    Layout.preferredWidth: root.keySize
                    Layout.preferredHeight: root.keySize
                    activeFocusOnTab: root.shortcutsEnabled
                    Accessible.role: Accessible.Button
                    Accessible.name: isAdd ? "Add text shortcut" : "Alt plus " + String(snippet?.key ?? "")
                    Accessible.description: isAdd ? "Create a new saved snippet" : String(snippet?.text ?? "")
                    Accessible.focusable: true
                    Accessible.onPressAction: keyItem.activate(false)

                    function activate(edit: bool): void {
                        if (isAdd) {
                            root.addRequested();
                            return;
                        }
                        root.snippetSelected(snippet);
                        if (edit)
                            root.snippetEditRequested(snippet);
                    }

                    Rectangle {
                        anchors.fill: parent
                        radius: DesignMetrics.radiusSmall
                        color: keyItem.selected ? ThemeRoles.accentContainer : ThemeRoles.surfaceHigh
                        border.width: keyItem.activeFocus || keyItem.selected ? 2 : 1
                        border.color: keyItem.selected ? ThemeRoles.accent : keyItem.activeFocus ? ThemeRoles.accent : ThemeRoles.outlineVariant
                        y: hover.hovered && root.shortcutsEnabled ? -MotionTokens.translation(MotionTokens.hoverLift) : 0
                        scale: tap.pressed ? MotionTokens.scaleValue(MotionTokens.pressedScale) : 1
                        Behavior on y { NumberAnimation { duration: MotionTokens.duration(MotionTokens.hoverPreferred); easing.type: MotionTokens.easingStandard } }
                        Behavior on scale { NumberAnimation { duration: tap.pressed ? MotionTokens.pressPreferred : MotionTokens.releasePreferred; easing.type: MotionTokens.easingStandard } }
                        MaterialIcon { anchors.centerIn: parent; visible: keyItem.isAdd; text: "add"; color: ThemeRoles.accent; fontStyle: Tokens.font.icon.large }
                        Text { anchors.centerIn: parent; visible: !keyItem.isAdd; text: String(keyItem.snippet?.key ?? ""); color: keyItem.selected ? ThemeRoles.onAccentContainer : ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.Bold }
                    }
                    Rectangle { visible: !keyItem.isAdd; width: 8; height: 8; radius: 4; anchors.right: parent.right; anchors.top: parent.top; color: ThemeRoles.accent }
                    Tooltip { requested: hover.hovered || keyItem.activeFocus; text: keyItem.isAdd ? "Add shortcut" : String(keyItem.snippet?.text ?? ""); anchors.top: parent.bottom; anchors.topMargin: DesignMetrics.space8; anchors.horizontalCenter: parent.horizontalCenter }
                    HoverHandler { id: hover; enabled: root.shortcutsEnabled }
                    TapHandler { id: tap; enabled: root.shortcutsEnabled; onTapped: keyItem.activate(false); onDoubleTapped: keyItem.activate(true) }
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Left) { root.focusIndex(index - 1); event.accepted = true; }
                        else if (event.key === Qt.Key_Right) { root.focusIndex(index + 1); event.accepted = true; }
                        else if (event.key === Qt.Key_Up) { root.focusIndex(index - 5); event.accepted = true; }
                        else if (event.key === Qt.Key_Down) { root.focusIndex(index + 5); event.accepted = true; }
                        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { keyItem.activate(true); event.accepted = true; }
                        else if (event.key === Qt.Key_Delete && !keyItem.isAdd) { root.snippetDeleteRequested(keyItem.snippet); event.accepted = true; }
                    }
                }
            }
        }

        StatusBadge {
            Layout.alignment: Qt.AlignHCenter
            status: root.shortcutsEnabled ? "success" : "neutral"
            icon: root.shortcutsEnabled ? "check_circle" : "pause_circle"
            text: root.shortcutsEnabled ? root.snippets.length + " saved" : "Disabled"
        }
    }
}
