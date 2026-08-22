import QtQuick
import Yesko.WinCalc 1.0

pragma ComponentBehavior: Bound

FocusScope {
    id: root
    property var engine
    property var theme
    property var metrics
    signal menuRequested()
    signal converterRequested()

    function activate(action) {
        if (action === "digit0") root.engine.pressDigit("0")
        else if (action === "digit1") root.engine.pressDigit("1")
        else if (action === "digit2") root.engine.pressDigit("2")
        else if (action === "digit3") root.engine.pressDigit("3")
        else if (action === "digit4") root.engine.pressDigit("4")
        else if (action === "digit5") root.engine.pressDigit("5")
        else if (action === "digit6") root.engine.pressDigit("6")
        else if (action === "digit7") root.engine.pressDigit("7")
        else if (action === "digit8") root.engine.pressDigit("8")
        else if (action === "digit9") root.engine.pressDigit("9")
        else if (action === "decimal") root.engine.pressDecimal()
        else if (action === "add") root.engine.pressOperator("+")
        else if (action === "subtract") root.engine.pressOperator("-")
        else if (action === "multiply") root.engine.pressOperator("*")
        else if (action === "divide") root.engine.pressOperator("/")
        else if (action === "equals") root.engine.pressEquals()
        else if (action === "percent") root.engine.pressPercent()
        else if (action === "sign") root.engine.pressSign()
        else if (action === "reciprocal") root.engine.pressReciprocal()
        else if (action === "square") root.engine.pressSquare()
        else if (action === "sqrt") root.engine.pressSquareRoot()
        else if (action === "clearEntry") root.engine.pressClearEntry()
        else if (action === "clear") root.engine.pressClear()
        else if (action === "backspace") root.engine.pressBackspace()
    }

    Rectangle {
        id: modeBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.metrics.modeBarHeight
        color: "transparent"

        IconButton {
            id: menuButton
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 30
            iconName: "menu"
            iconColor: root.theme.primaryText
            hoverColor: root.theme.functionHover
            pressedColor: root.theme.functionPressed
            onClicked: root.menuRequested()
        }
        Text {
            anchors.left: menuButton.right
            anchors.leftMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            text: "Standard"
            color: root.theme.primaryText
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: root.metrics.modeFontSize
        }
        IconButton {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 34
            height: 30
            iconName: "history"
            iconColor: root.theme.secondaryText
            hoverColor: root.theme.functionHover
            pressedColor: root.theme.functionPressed
            enabled: false
        }
    }

    CalculatorDisplay {
        id: display
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: modeBar.bottom
        height: root.metrics.displayHeight
        value: root.engine.displayText
        expression: root.engine.expressionText
        primaryText: root.theme.primaryText
        secondaryText: root.theme.secondaryText
        valueFontSize: root.metrics.displayFontSize
        expressionFontSize: root.metrics.expressionFontSize
    }

    MemoryBar {
        id: memoryBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: display.bottom
        height: root.metrics.memoryBarHeight
        engine: root.engine
        theme: root.theme
        metrics: root.metrics
        onConverterRequested: root.converterRequested()
    }

    Item {
        id: buttonArea
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: memoryBar.bottom
        anchors.bottom: parent.bottom

        ListModel {
            id: standardButtonModel
            ListElement { buttonLabel: "%"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "percent" }
            ListElement { buttonLabel: "CE"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "clearEntry" }
            ListElement { buttonLabel: "C"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "clear" }
            ListElement { buttonLabel: ""; buttonIcon: "backspace"; buttonVariant: "function"; buttonAction: "backspace" }
            ListElement { buttonLabel: "1/x"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "reciprocal" }
            ListElement { buttonLabel: "x²"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "square" }
            ListElement { buttonLabel: "√x"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "sqrt" }
            ListElement { buttonLabel: "÷"; buttonIcon: ""; buttonVariant: "operator"; buttonAction: "divide" }
            ListElement { buttonLabel: "7"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit7" }
            ListElement { buttonLabel: "8"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit8" }
            ListElement { buttonLabel: "9"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit9" }
            ListElement { buttonLabel: "×"; buttonIcon: ""; buttonVariant: "operator"; buttonAction: "multiply" }
            ListElement { buttonLabel: "4"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit4" }
            ListElement { buttonLabel: "5"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit5" }
            ListElement { buttonLabel: "6"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit6" }
            ListElement { buttonLabel: "−"; buttonIcon: ""; buttonVariant: "operator"; buttonAction: "subtract" }
            ListElement { buttonLabel: "1"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit1" }
            ListElement { buttonLabel: "2"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit2" }
            ListElement { buttonLabel: "3"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit3" }
            ListElement { buttonLabel: "+"; buttonIcon: ""; buttonVariant: "operator"; buttonAction: "add" }
            ListElement { buttonLabel: "±"; buttonIcon: ""; buttonVariant: "function"; buttonAction: "sign" }
            ListElement { buttonLabel: "0"; buttonIcon: ""; buttonVariant: "number"; buttonAction: "digit0" }
            ListElement { buttonLabel: "."; buttonIcon: ""; buttonVariant: "number"; buttonAction: "decimal" }
            ListElement { buttonLabel: "="; buttonIcon: ""; buttonVariant: "equals"; buttonAction: "equals" }
        }

        Grid {
            id: buttonGrid
            anchors.fill: parent
            columns: 4
            columnSpacing: root.metrics.buttonGap
            rowSpacing: root.metrics.buttonGap

            Repeater {
                model: standardButtonModel
                delegate: Item {
                    id: buttonDelegate
                    required property string buttonLabel
                    required property string buttonIcon
                    required property string buttonVariant
                    required property string buttonAction
                    width: (buttonGrid.width - root.metrics.buttonGap * 3) / 4
                    height: (buttonGrid.height - root.metrics.buttonGap * 5) / 6

                    CalcButton {
                        anchors.fill: parent
                        label: buttonDelegate.buttonLabel
                        iconName: buttonDelegate.buttonIcon
                        variant: buttonDelegate.buttonVariant
                        radius: root.metrics.buttonRadius
                        fontSize: root.metrics.buttonFontSize
                        primaryText: root.theme.primaryText
                        disabledText: root.theme.disabledText
                        focusBorder: root.theme.focusBorder
                        numberNormal: root.theme.numberNormal
                        numberHover: root.theme.numberHover
                        numberPressed: root.theme.numberPressed
                        functionNormal: root.theme.functionNormal
                        functionHover: root.theme.functionHover
                        functionPressed: root.theme.functionPressed
                        operatorNormal: root.theme.operatorNormal
                        operatorHover: root.theme.operatorHover
                        operatorPressed: root.theme.operatorPressed
                        equalsNormal: root.theme.equalsNormal
                        equalsHover: root.theme.equalsHover
                        equalsPressed: root.theme.equalsPressed
                        borderColor: root.theme.buttonBorder
                        onClicked: root.activate(buttonDelegate.buttonAction)
                    }
                }
            }
        }
    }
}
