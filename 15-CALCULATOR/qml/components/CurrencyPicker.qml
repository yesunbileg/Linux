import QtQuick
import Yesko.WinCalc 1.0

pragma ComponentBehavior: Bound

Item {
    id: root
    property var theme
    property var metrics
    property string selectedCode: "MNT"
    property string selectedName: "Mongolian Tögrög"
    property bool expanded: false
    property string searchQuery: ""
    signal selected(string code)

    implicitHeight: 54
    z: expanded ? 40 : 1

    onExpandedChanged: {
        if (expanded) {
            searchInput.text = searchQuery
            searchInput.forceActiveFocus()
        } else {
            searchQuery = ""
            searchInput.text = ""
        }
    }

    function matches(code, name) {
        const query = root.searchQuery.trim().toLowerCase()
        return query === "" || (code + " " + name).toLowerCase().indexOf(query) >= 0
    }

    ListModel {
        id: currencyModel
        ListElement { code: "MNT"; currencyName: "Mongolian Tögrög"; symbol: "₮" }
        ListElement { code: "USD"; currencyName: "United States Dollar"; symbol: "$" }
        ListElement { code: "EUR"; currencyName: "Euro"; symbol: "€" }
        ListElement { code: "GBP"; currencyName: "British Pound"; symbol: "£" }
        ListElement { code: "JPY"; currencyName: "Japanese Yen"; symbol: "¥" }
        ListElement { code: "CNY"; currencyName: "Chinese Yuan"; symbol: "¥" }
        ListElement { code: "KRW"; currencyName: "South Korean Won"; symbol: "₩" }
        ListElement { code: "RUB"; currencyName: "Russian Ruble"; symbol: "₽" }
        ListElement { code: "AUD"; currencyName: "Australian Dollar"; symbol: "$" }
        ListElement { code: "CAD"; currencyName: "Canadian Dollar"; symbol: "$" }
        ListElement { code: "CHF"; currencyName: "Swiss Franc"; symbol: "CHF" }
        ListElement { code: "SGD"; currencyName: "Singapore Dollar"; symbol: "$" }
        ListElement { code: "HKD"; currencyName: "Hong Kong Dollar"; symbol: "$" }
        ListElement { code: "INR"; currencyName: "Indian Rupee"; symbol: "₹" }
        ListElement { code: "TRY"; currencyName: "Turkish Lira"; symbol: "₺" }
        ListElement { code: "THB"; currencyName: "Thai Baht"; symbol: "฿" }
        ListElement { code: "AED"; currencyName: "United Arab Emirates Dirham"; symbol: "د.إ" }
        ListElement { code: "SEK"; currencyName: "Swedish Krona"; symbol: "kr" }
        ListElement { code: "NOK"; currencyName: "Norwegian Krone"; symbol: "kr" }
        ListElement { code: "PLN"; currencyName: "Polish Złoty"; symbol: "zł" }
        ListElement { code: "BRL"; currencyName: "Brazilian Real"; symbol: "R$" }
        ListElement { code: "ZAR"; currencyName: "South African Rand"; symbol: "R" }
    }

    Rectangle {
        id: face
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: parent.height
        radius: 7
        color: mouse.pressed ? root.theme.numberPressed : (mouse.containsMouse ? root.theme.converterHover : root.theme.converterInput)
        border.width: root.expanded ? 1 : 0
        border.color: root.theme.focusBorder

        Column {
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1
            Text {
                text: root.selectedCode
                color: root.theme.primaryText
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: 16
                font.weight: Font.DemiBold
            }
            Text {
                text: root.selectedName
                color: root.theme.secondaryText
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: 10
                elide: Text.ElideRight
                width: face.width - 42
            }
        }

        IconGlyph {
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            name: "chevron"
            rotation: root.expanded ? 180 : 0
            color: root.theme.secondaryText
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }

    Rectangle {
        id: popup
        visible: root.expanded
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: face.bottom
        anchors.topMargin: 4
        height: 250
        radius: 7
        color: root.theme.windowBackground
        border.width: 1
        border.color: root.theme.windowBorder
        clip: true

        TextInput {
            id: searchInput
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 8
            height: 34
            text: root.searchQuery
            color: root.theme.primaryText
            selectionColor: root.theme.focusBorder
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: 13
            clip: true
            onTextChanged: root.searchQuery = text
            Rectangle {
                anchors.fill: parent
                z: -1
                radius: 5
                color: root.theme.converterInput
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "Search currency"
                color: root.theme.disabledText
                visible: searchInput.text.length === 0
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: 12
            }
        }

        ListView {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: searchInput.bottom
            anchors.bottom: parent.bottom
            anchors.margins: 4
            clip: true
            model: currencyModel
            delegate: Item {
                id: currencyDelegate
                required property string code
                required property string currencyName
                required property string symbol
                property bool matches: root.matches(code, currencyName)
                width: ListView.view.width
                height: matches ? 40 : 0
                visible: matches

                Rectangle {
                    anchors.fill: parent
                    radius: 5
                    color: pickMouse.containsMouse ? root.theme.converterHover : "transparent"
                }
                Row {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10
                    Text {
                        text: currencyDelegate.code
                        color: root.theme.primaryText
                        font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        width: 42
                    }
                    Text {
                        text: currencyDelegate.currencyName
                        color: root.theme.secondaryText
                        font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                        font.pixelSize: 12
                    }
                }
                MouseArea {
                    id: pickMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.selected(currencyDelegate.code)
                        root.searchQuery = ""
                        root.expanded = false
                    }
                }
            }
        }
    }
}
