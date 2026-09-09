import QtQuick
import QtQuick.Controls

Item {
    id: root
    property string value: "0"
    property string expression: ""
    property color primaryText: "#f4f4f4"
    property color secondaryText: "#bdbdbd"
    property int valueFontSize: 42
    property int expressionFontSize: 12
    readonly property bool valueIsLong: value.length > 24

    Text {
        id: expressionText
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.left: parent.left
        height: 22
        text: root.expression
        color: root.secondaryText
        font.family: "Segoe UI, Segoe UI Variable, sans-serif"
        font.pixelSize: root.expressionFontSize
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideLeft
    }
    Row {
        id: valueText
        anchors.right: parent.right
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        height: parent.height - expressionText.height
        spacing: 8
        layoutDirection: Qt.RightToLeft

        Text {
            visible: root.valueIsLong
            anchors.verticalCenter: parent.verticalCenter
            text: "See more"
            color: root.secondaryText
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: 12

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                cursorShape: Qt.PointingHandCursor
                onClicked: fullValuePopup.open()
            }
        }
        Text {
            width: root.valueIsLong ? parent.width - 72 : parent.width
            anchors.verticalCenter: parent.verticalCenter
            text: root.valueIsLong ? root.value.slice(0, 21) + "…" : root.value
            color: root.primaryText
            font.family: "Segoe UI Variable, Segoe UI, sans-serif"
            font.pixelSize: root.valueFontSize
            font.weight: Font.Normal
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideLeft
            minimumPixelSize: 18
            fontSizeMode: Text.HorizontalFit
        }
    }

    Popup {
        id: fullValuePopup
        width: root.width
        height: 116
        x: 0
        y: root.height - height
        modal: true
        focus: true
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        padding: 12

        background: Rectangle {
            radius: 7
            color: "#2b2b2b"
            border.width: 1
            border.color: root.secondaryText
        }
        contentItem: TextEdit {
            text: root.value
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            color: root.primaryText
            selectionColor: "#4b8fbd"
            font.family: "Segoe UI Variable, Segoe UI, sans-serif"
            font.pixelSize: 18
            verticalAlignment: TextEdit.AlignVCenter
        }
    }
}
