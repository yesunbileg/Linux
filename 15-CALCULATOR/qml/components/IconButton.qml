import QtQuick
import Yesko.WinCalc 1.0

Item {
    id: root
    property string iconName: "menu"
    property color iconColor: "#f4f4f4"
    property color hoverColor: "#353535"
    property color pressedColor: "#454545"
    signal clicked()

    implicitWidth: 34
    implicitHeight: 30

    Rectangle {
        anchors.fill: parent
        radius: 4
        color: mouse.pressed ? root.pressedColor : (mouse.containsMouse ? root.hoverColor : "transparent")
        Behavior on color { ColorAnimation { duration: 90 } }
    }
    IconGlyph {
        anchors.centerIn: parent
        width: 16
        height: 16
        name: root.iconName
        color: root.enabled ? root.iconColor : "#666666"
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
