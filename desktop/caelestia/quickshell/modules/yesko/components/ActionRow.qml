pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common

ConnectedRect {
    id: root

    required property string label
    property string description
    property string icon: "play_arrow"
    property string buttonText: "Run"
    property bool dangerous
    property bool primary
    property bool first
    property bool last
    property bool actionEnabled: true
    property bool reducedMotion: false
    signal triggered

    Layout.fillWidth: true
    implicitHeight: layout.implicitHeight + Tokens.padding.medium * 2

    RowLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.medium

        MaterialIcon {
            text: root.icon
            color: root.dangerous ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.medium
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: root.label
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                visible: root.description.length > 0
                text: root.description
                color: Colours.palette.m3outline
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }
        }

        TextButton {
            enabled: root.actionEnabled
            scale: 1
            text: root.buttonText
            type: root.primary || root.dangerous ? TextButton.Filled : TextButton.Tonal
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: root.buttonText
            Accessible.description: root.description
            onClicked: root.triggered()
        }
    }
}
