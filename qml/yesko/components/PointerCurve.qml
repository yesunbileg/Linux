import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

Item {
    id: root
    required property var backend
    property real sensitivity: Number(backend.moduleData("touchpad").pointer?.sensitivity ?? backend.formValue("pointer", "sensitivity", "0.3"))
    property string profile: backend.moduleData("touchpad").pointer?.accel_profile ?? backend.formValue("pointer", "profile", "adaptive")
    property bool enabled: true
    implicitHeight: 178
    Layout.fillWidth: true

    function clamp(value, low, high) { return Math.max(low, Math.min(high, value)); }
    function pointY() { return curve.height - ((sensitivity + 1) / 2) * curve.height; }
    function updateFromPoint(y) {
        const next = clamp(1 - (y / curve.height) * 2, -1, 1);
        sensitivity = Math.round(next * 20) / 20;
        backend.setFormValue("pointer", "sensitivity", sensitivity.toFixed(2));
    }
    function adjustByWheel(delta) {
        const next = clamp(Number(sensitivity) + delta * 0.05, -1, 1);
        sensitivity = Math.round(next * 20) / 20;
        backend.setFormValue("pointer", "sensitivity", sensitivity.toFixed(2));
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.extraSmall
        RowLayout {
            Layout.fillWidth: true
            StyledText { text: "Pointer acceleration curve"; font: Tokens.font.label.large; Layout.fillWidth: true }
            StyledText { text: "Sensitivity " + Number(root.sensitivity).toFixed(2); color: Colours.palette.m3onSurfaceVariant }
        }
        Item {
            id: curve
            Layout.fillWidth: true
            Layout.preferredHeight: 112
            Rectangle { anchors.fill: parent; radius: Tokens.rounding.small; color: Colours.tPalette.m3surfaceContainerHigh; border.width: 1; border.color: Colours.palette.m3outlineVariant }
            Canvas {
                id: curveCanvas
                anchors.fill: parent
                anchors.margins: 12
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.clearRect(0, 0, width, height);
                    ctx.strokeStyle = Colours.palette.m3outlineVariant;
                    ctx.lineWidth = 1;
                    ctx.beginPath(); ctx.moveTo(0, height); ctx.lineTo(width, 0); ctx.stroke();
                    ctx.strokeStyle = Colours.palette.m3primary;
                    ctx.lineWidth = 3;
                    ctx.beginPath(); ctx.moveTo(0, height); ctx.quadraticCurveTo(width * 0.58, height - root.sensitivity * height * 0.42, width, 0); ctx.stroke();
                }
                Connections { target: root; function onSensitivityChanged() { curveCanvas.requestPaint(); } }
            }
            Rectangle {
                id: point
                z: 2
                width: 18; height: 18; radius: 9
                x: curve.width * 0.58 - width / 2
                y: root.pointY() - height / 2
                color: root.enabled ? Colours.palette.m3primary : Colours.palette.m3outline
                border.width: 2; border.color: Colours.palette.m3onPrimary
                MouseArea {
                    anchors.fill: parent
                    enabled: root.enabled
                    cursorShape: Qt.SizeVerCursor
                    onPositionChanged: if (pressed) root.updateFromPoint(root.clamp(point.y + mouseY - height / 2, 0, curve.height - height))
                }
            }
            MouseArea {
                anchors.fill: parent
                z: 1
                acceptedButtons: Qt.NoButton
                onWheel: function(wheel) {
                    if (!root.enabled)
                        return;
                    root.adjustByWheel(wheel.angleDelta.y > 0 ? 1 : -1);
                    wheel.accepted = true;
                }
            }
            Text { anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 8; text: "slower"; color: Colours.palette.m3outline; font.pixelSize: 11 }
            Text { anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 8; text: "faster"; color: Colours.palette.m3outline; font.pixelSize: 11 }
        }
        StyledText { text: "Drag the point or scroll over the graph. Adaptive mode makes fast movements travel farther."; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small }
    }
}
