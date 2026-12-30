import QtQuick
import Yesko.WinCalc 1.0

Item {
    id: root
    property string label: ""
    property string iconName: ""
    property string variant: "number"
    property color primaryText: "#f4f4f4"
    property color disabledText: "#6f6f6f"
    property color focusBorder: "#76b9ed"
    property color numberNormal: "#323232"
    property color numberHover: "#3e3e3e"
    property color numberPressed: "#484848"
    property color functionNormal: "#2b2b2b"
    property color functionHover: "#373737"
    property color functionPressed: "#424242"
    property color operatorNormal: "#323232"
    property color operatorHover: "#414141"
    property color operatorPressed: "#505050"
    property color equalsNormal: "#76b9ed"
    property color equalsHover: "#8bc7f4"
    property color equalsPressed: "#5fa8df"
    property color borderColor: "#4a4a4a"
    property int radius: 7
    property int fontSize: 18
    signal clicked()

    implicitHeight: 58
    implicitWidth: 80

    function normalColor() {
        if (variant === "equals") return equalsNormal
        if (variant === "operator") return operatorNormal
        if (variant === "function") return functionNormal
        return numberNormal
    }
    function hoverColor() {
        if (variant === "equals") return equalsHover
        if (variant === "operator") return operatorHover
        if (variant === "function") return functionHover
        return numberHover
    }
    function pressedColor() {
        if (variant === "equals") return equalsPressed
        if (variant === "operator") return operatorPressed
        if (variant === "function") return functionPressed
        return numberPressed
    }

    Rectangle {
        id: surface
        anchors.fill: parent
        radius: root.radius
        color: !root.enabled ? Qt.darker(root.normalColor(), 1.08) : (mouse.pressed ? root.pressedColor() : (mouse.containsMouse ? root.hoverColor() : root.normalColor()))
        border.width: keyboardFocus.activeFocus ? 1 : 0
        border.color: root.focusBorder
        Behavior on color { ColorAnimation { duration: 80 } }
    }
    Text {
        anchors.centerIn: surface
        text: root.label
        color: root.enabled ? root.primaryText : root.disabledText
        font.family: "Segoe UI, Segoe UI Variable, sans-serif"
        font.pixelSize: root.fontSize
        font.weight: root.variant === "equals" ? Font.DemiBold : Font.Normal
        visible: root.iconName === ""
    }
    IconGlyph {
        anchors.centerIn: surface
        width: 21
        height: 21
        name: root.iconName
        color: root.enabled ? root.primaryText : root.disabledText
        visible: root.iconName !== ""
    }
    FocusScope {
        id: keyboardFocus
        anchors.fill: parent
        focus: false
        activeFocusOnTab: root.enabled
        // Enter always evaluates the calculator; Space activates this button.
        Keys.onSpacePressed: function(event) {
            if (!event.isAutoRepeat) root.clicked()
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabled
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
        onPressed: keyboardFocus.forceActiveFocus()
    }
}
