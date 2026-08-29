import QtQuick
import QtQuick.Window
import Yesko.WinCalc 1.0

Window {
    id: window
    visible: true
    width: metrics.windowWidth
    height: metrics.windowHeight
    minimumWidth: metrics.minimumWidth
    minimumHeight: metrics.minimumHeight
    title: "Calculator"
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.Window

    Metrics { id: metrics }
    WindowsDark { id: darkTheme }

    CalculatorWindow {
        id: calculatorWindow
        anchors.fill: parent
        engine: calculator
        converter: currencyConverter
        targetWindow: window
        theme: darkTheme
        metrics: metrics
    }

    function toggleWindow() {
        calculatorWindow.toggleWindow()
    }

    Component.onCompleted: {
        calculatorWindow.focusInput()
        if (Screen.width > width) x = Screen.width - width - metrics.rightMargin
        if (Screen.height > height) y = metrics.topMargin
    }
}
