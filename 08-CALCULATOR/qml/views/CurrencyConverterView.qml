import QtQuick
import Yesko.WinCalc 1.0

pragma ComponentBehavior: Bound

FocusScope {
    id: root
    property var converter
    property var theme
    property var metrics
    signal backRequested()
    signal copyRequested(string text)

    function focusAmountInput() {
        amountInput.forceActiveFocus()
    }

    onVisibleChanged: {
        if (visible) {
            root.converter.open()
            Qt.callLater(root.focusAmountInput)
        }
    }

    Rectangle {
        anchors.fill: parent
        color: "transparent"
    }

    Column {
        anchors.fill: parent
        spacing: 10

        Row {
            width: parent.width
            height: root.metrics.modeBarHeight
            spacing: 8

            IconButton {
                width: 34
                height: 30
                anchors.verticalCenter: parent.verticalCenter
                iconName: "back"
                iconColor: root.theme.primaryText
                hoverColor: root.theme.functionHover
                pressedColor: root.theme.functionPressed
                onClicked: root.backRequested()
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Money converter"
                color: root.theme.primaryText
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: root.metrics.modeFontSize
            }
            Item { width: Math.max(0, parent.width - 240); height: 1 }
            IconButton {
                width: 34
                height: 30
                anchors.verticalCenter: parent.verticalCenter
                iconName: "refresh"
                iconColor: root.theme.secondaryText
                hoverColor: root.theme.functionHover
                pressedColor: root.theme.functionPressed
                enabled: !root.converter.loading
                onClicked: root.converter.refresh()
            }
        }

        Text {
            text: "Amount"
            color: root.theme.secondaryText
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: 12
        }

        Rectangle {
            width: parent.width
            height: 58
            radius: 7
            color: root.theme.converterInput
            border.width: amountInput.activeFocus ? 1 : 0
            border.color: root.theme.focusBorder

            TextInput {
                id: amountInput
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                verticalAlignment: TextInput.AlignVCenter
                text: root.converter.amountText
                color: root.theme.primaryText
                selectionColor: root.theme.focusBorder
                font.family: "Segoe UI Variable, Segoe UI, sans-serif"
                font.pixelSize: 28
                inputMethodHints: Qt.ImhFormattedNumbersOnly
                validator: RegularExpressionValidator { regularExpression: /^\d*(\.\d*)?$/ }
                onTextChanged: {
                    if (activeFocus) root.converter.amountText = text
                }
                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_C
                            && (event.modifiers & Qt.ControlModifier)) {
                        if (root.converter.hasRate
                                && root.converter.resultText.length > 0) {
                            root.copyRequested(root.converter.resultText)
                        }
                        event.accepted = true
                    }
                }
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 14
                anchors.verticalCenter: parent.verticalCenter
                text: root.converter.currencySymbol(root.converter.fromCurrency)
                color: root.theme.secondaryText
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: 18
            }
        }

        Row {
            id: currencyRow
            width: parent.width
            height: 54
            spacing: 6
            // Keep either currency popup above the result/status cards below.
            z: 20

            CurrencyPicker {
                width: (parent.width - 46) / 2
                height: parent.height
                theme: root.theme
                metrics: root.metrics
                selectedCode: root.converter.fromCurrency
                selectedName: root.converter.currencyName(root.converter.fromCurrency)
                onSelected: function(code) { root.converter.fromCurrency = code }
            }
            IconButton {
                width: 34
                height: 34
                anchors.verticalCenter: parent.verticalCenter
                iconName: "swap"
                iconColor: root.theme.primaryText
                hoverColor: root.theme.functionHover
                pressedColor: root.theme.functionPressed
                onClicked: root.converter.swapCurrencies()
            }
            CurrencyPicker {
                width: (parent.width - 46) / 2
                height: parent.height
                theme: root.theme
                metrics: root.metrics
                selectedCode: root.converter.toCurrency
                selectedName: root.converter.currencyName(root.converter.toCurrency)
                onSelected: function(code) { root.converter.toCurrency = code }
            }
        }

        Rectangle {
            width: parent.width
            height: 118
            radius: 8
            color: root.theme.converterSurface
            border.width: 1
            border.color: root.theme.windowBorder

            Column {
                anchors.fill: parent
                anchors.margins: 14
                spacing: 4
                Text {
                    text: root.converter.hasRate ? "Converted amount" : "Waiting for rate"
                    color: root.theme.secondaryText
                    font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                    font.pixelSize: 12
                }
                Row {
                    width: parent.width
                    height: 42
                    spacing: 6

                    Text {
                        width: parent.width - copyButton.width - parent.spacing
                        text: root.converter.resultText
                        color: root.theme.primaryText
                        font.family: "Segoe UI Variable, Segoe UI, sans-serif"
                        font.pixelSize: 30
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    IconButton {
                        id: copyButton
                        width: 34
                        height: 34
                        anchors.verticalCenter: parent.verticalCenter
                        iconName: "copy"
                        iconColor: root.theme.secondaryText
                        hoverColor: root.theme.functionHover
                        pressedColor: root.theme.functionPressed
                        enabled: root.converter.hasRate && root.converter.resultText.length > 0
                        onClicked: root.copyRequested(root.converter.resultText)
                    }
                }
                Text {
                    text: root.converter.hasRate ? root.converter.toCurrency : ""
                    color: root.theme.secondaryText
                    font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                    font.pixelSize: 12
                }
            }
        }

        Text {
            width: parent.width
            text: root.converter.rateText
            color: root.theme.secondaryText
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: 12
            elide: Text.ElideRight
        }
        Text {
            width: parent.width
            text: root.converter.statusText
            color: root.converter.loading ? root.theme.focusBorder : root.theme.secondaryText
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: 11
            elide: Text.ElideRight
        }

        Rectangle {
            width: parent.width
            height: 42
            radius: 6
            color: refreshMouse.pressed ? root.theme.operatorPressed : (refreshMouse.containsMouse ? root.theme.operatorHover : root.theme.operatorNormal)
            Text {
                anchors.centerIn: parent
                text: root.converter.loading ? "Updating rates…" : "Refresh rates"
                color: root.theme.primaryText
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: 13
            }
            MouseArea {
                id: refreshMouse
                anchors.fill: parent
                enabled: !root.converter.loading
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.converter.refresh()
            }
        }
    }
}
