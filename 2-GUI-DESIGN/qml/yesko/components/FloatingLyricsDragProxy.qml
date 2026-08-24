pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

StyledRect {
    id: root

    required property ShellScreen screen
    required property real screenXOffset
    required property real screenYOffset

    visible: FloatingLyrics.dragging && FloatingLyrics.dragFromDashboard && FloatingLyrics.screenName === screen.name
    x: FloatingLyrics.proxyX - screenXOffset
    y: FloatingLyrics.proxyY - screenYOffset
    width: Math.min(260, screen.width)
    height: titleRow.implicitHeight + Tokens.padding.medium * 2

    color: FloatingLyrics.transparentBackground ? "transparent" : Colours.tPalette.m3surface
    radius: FloatingLyrics.transparentBackground ? 0 : Tokens.rounding.large
    border.width: FloatingLyrics.transparentBackground ? 0 : 1
    border.color: Colours.palette.m3primary
    opacity: 1

    RowLayout {
        id: titleRow

        anchors.fill: parent
        anchors.margins: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        MaterialIcon {
            Layout.topMargin: Math.round(fontInfo.pointSize * 0.12)
            text: "lyrics"
            color: Colours.palette.m3primary
            fontStyle: Tokens.font.icon.medium
        }

        StyledText {
            text: qsTr("Lyrics")
            font: Tokens.font.title.medium
        }

        Item {
            Layout.fillWidth: true
        }

        MaterialIcon {
            text: "drag_indicator"
            color: Colours.palette.m3onSurfaceVariant
            fontStyle: Tokens.font.icon.small
        }
    }
}
