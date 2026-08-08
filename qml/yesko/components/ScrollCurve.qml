import QtQuick
import QtQuick.Layouts
import Caelestia
import Caelestia.Config
import qs.components

Item {
    id: root
    required property var backend
    property real factor: Number(backend.moduleData("touchpad").pointer?.scroll_factor ?? backend.formValue("pointer", "scroll_factor", "0.30"))
    property bool enabled: true
    implicitHeight: 150
    Layout.fillWidth: true

    function clamp(value) { return Math.max(0.1, Math.min(2.0, value)); }
    function adjust(delta) {
        factor = Math.round(clamp(factor + delta * 0.05) * 20) / 20;
        backend.setFormValue("pointer", "scroll_factor", factor.toFixed(2));
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.extraSmall
        RowLayout {
            Layout.fillWidth: true
            StyledText { text: "Scroll speed"; font: Tokens.font.label.large; Layout.fillWidth: true }
            StyledText { text: Number(root.factor).toFixed(2) + "×"; color: Colours.palette.m3onSurfaceVariant }
        }
        Item {
            id: graph
            Layout.fillWidth: true
            Layout.preferredHeight: 92
            Rectangle { anchors.fill: parent; radius: Tokens.rounding.small; color: Colours.tPalette.m3surfaceContainerHigh; border.width: 1; border.color: Colours.palette.m3outlineVariant }
            Rectangle {
                id: point
                z: 2
                width: 18; height: 18; radius: 9
                x: graph.width * 0.55 - width / 2
                y: graph.height - ((root.factor - 0.1) / 1.9) * graph.height - height / 2
                color: root.enabled ? Colours.palette.m3primary : Colours.palette.m3outline
                border.width: 2; border.color: Colours.palette.m3onPrimary
                MouseArea {
                    anchors.fill: parent
                    enabled: root.enabled
                    onPositionChanged: if (pressed) {
                        const y = Math.max(0, Math.min(graph.height - height, point.y + mouseY - height / 2));
                        root.factor = Math.round((0.1 + (1 - y / graph.height) * 1.9) * 20) / 20;
                        root.backend.setFormValue("pointer", "scroll_factor", root.factor.toFixed(2));
                    }
                }
            }
            MouseArea {
                anchors.fill: parent
                z: 1
                acceptedButtons: Qt.NoButton
                onWheel: function(wheel) { if (root.enabled) { root.adjust(wheel.angleDelta.y > 0 ? 1 : -1); wheel.accepted = true; } }
            }
            Text { anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 8; text: "slower"; color: Colours.palette.m3outline; font.pixelSize: 11 }
            Text { anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8; text: "faster"; color: Colours.palette.m3outline; font.pixelSize: 11 }
        }
        StyledText { text: "Adjust scrolling separately from pointer movement."; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small }
    }
}
