import QtQuick

Item {
    id: root
    property var targetWindow
    property var theme
    property var metrics

    Rectangle {
        anchors.fill: parent
        color: "transparent"
    }
    Text {
        anchors.left: parent.left
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        text: "Calculator"
        color: root.theme.primaryText
        font.family: "Segoe UI, Segoe UI Variable, sans-serif"
        font.pixelSize: root.metrics.titleFontSize
    }
    MouseArea {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        z: 1
        anchors.rightMargin: 0
        acceptedButtons: Qt.LeftButton
        onPressed: {
            if (root.targetWindow && root.targetWindow.startSystemMove) root.targetWindow.startSystemMove()
        }
    }
}
