import QtQuick

Item {
    id: root
    property string value: "0"
    property string expression: ""
    property color primaryText: "#f4f4f4"
    property color secondaryText: "#bdbdbd"
    property int valueFontSize: 42
    property int expressionFontSize: 12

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
    Text {
        id: valueText
        anchors.right: parent.right
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        height: parent.height - expressionText.height
        text: root.value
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
