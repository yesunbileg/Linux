pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.nexus.common

ConnectedRect {
    id: root

    property string text
    property string subtext
    property bool checked
    property real horizontalPadding: Tokens.padding.largeIncreased
    property real verticalPadding: Tokens.padding.medium

    signal toggled(bool checked)

    Layout.fillWidth: true
    activeFocusOnTab: true
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.text
    Accessible.description: root.subtext
    Accessible.checked: root.checked
    implicitHeight: Math.max(textBlock.implicitHeight, switchTrack.implicitHeight) + verticalPadding * 2
    opacity: enabled ? 1 : 0.55

    Rectangle {
        anchors.fill: parent
        color: "transparent"
        radius: Tokens.rounding.medium
        border.width: root.activeFocus ? 2 : 0
        border.color: Colours.palette.m3primary
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.horizontalPadding
        anchors.rightMargin: root.horizontalPadding
        spacing: Tokens.spacing.medium

        Item {
            id: textBlock

            Layout.fillWidth: true
            implicitHeight: titleText.implicitHeight + (detailText.visible ? detailText.implicitHeight : 0)

            StyledText {
                id: titleText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                text: root.text
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                id: detailText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: titleText.bottom
                visible: root.subtext.length > 0
                text: root.subtext
                color: Colours.palette.m3outline
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        StyledRect {
            id: switchTrack

            implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2
            implicitWidth: implicitHeight * 1.7
            radius: Tokens.rounding.full
            color: root.checked ? Colours.palette.m3primary : Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)

            StyledRect {
                anchors.verticalCenter: parent.verticalCenter
                x: root.checked ? parent.width - width - Tokens.padding.extraSmall / 2 : Tokens.padding.extraSmall / 2
                implicitWidth: parent.height - Tokens.padding.extraSmall
                implicitHeight: implicitWidth
                radius: Tokens.rounding.full
                color: root.checked ? Colours.palette.m3onPrimary : Colours.palette.m3outline

                MaterialIcon {
                    anchors.centerIn: parent
                    text: root.checked ? "check" : "close"
                    color: root.checked ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHighest
                    fontStyle: Tokens.font.icon.small
                }

                Behavior on x { Anim { type: Anim.FastSpatial } }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            root.activate();
        }
    }

    function activate(): void { root.toggled(!root.checked); }

    Keys.onSpacePressed: event => { root.activate(); event.accepted = true; }
    Keys.onReturnPressed: event => { root.activate(); event.accepted = true; }
}
