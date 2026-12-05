import QtQuick
import QtQuick.Window
import Yesko.WinCalc 1.0

pragma ComponentBehavior: Bound

FocusScope {
    id: root
    property var engine
    property var targetWindow
    property var theme
    property var metrics
    property var converter
    property bool menuOpen: false
    property bool converterOpen: false

    function focusInput() {
        if (root.converterOpen) currencyConverterView.focusAmountInput()
        else standard.forceActiveFocus()
    }

    function copyCurrentOutput() {
        const text = root.converterOpen
            ? root.converter.resultText
            : root.engine.displayText
        if (!text || (root.converterOpen && !root.converter.hasRate)) return
        clipboardBridge.copyText(text)
        copiedToastAnimation.restart()
    }

    function toggleWindow() {
        if (!root.targetWindow) return

        if (root.targetWindow.visible && root.targetWindow.visibility !== Window.Minimized) {
            Qt.quit()
            return
        }

        root.targetWindow.showNormal()
        root.targetWindow.raise()
        root.targetWindow.requestActivate()
        focusInput()
    }

    Rectangle {
        anchors.fill: parent
        radius: root.metrics.windowRadius
        color: root.theme.windowBackground
        border.width: 1
        border.color: root.theme.windowBorder
        clip: true
    }

    TitleBar {
        id: titleBar
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: root.metrics.titleBarHeight
        targetWindow: root.targetWindow
        theme: root.theme
        metrics: root.metrics
    }

    StandardView {
        id: standard
        visible: !root.converterOpen
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: titleBar.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.metrics.contentMargin
        anchors.rightMargin: root.metrics.contentMargin
        anchors.bottomMargin: root.metrics.contentMargin
        engine: root.engine
        theme: root.theme
        metrics: root.metrics
        focus: true
        onMenuRequested: root.menuOpen = !root.menuOpen
        onConverterRequested: root.converterOpen = true
    }

    CurrencyConverterView {
        id: currencyConverterView
        visible: root.converterOpen
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: titleBar.bottom
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.metrics.contentMargin
        anchors.rightMargin: root.metrics.contentMargin
        anchors.bottomMargin: root.metrics.contentMargin
        converter: root.converter
        theme: root.theme
        metrics: root.metrics
        focus: root.converterOpen
        onBackRequested: root.converterOpen = false
        onCopyRequested: root.copyCurrentOutput()
    }

    Rectangle {
        id: copiedToast
        z: 30
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: lift
        width: 92
        height: 34
        radius: 8
        color: root.theme.converterSurface
        border.width: 1
        border.color: root.theme.windowBorder
        opacity: 0
        visible: opacity > 0
        property real lift: 0

        Text {
            anchors.centerIn: parent
            text: "Copied"
            color: root.theme.primaryText
            font.family: "Segoe UI, Segoe UI Variable, sans-serif"
            font.pixelSize: 13
        }
    }

    SequentialAnimation {
        id: copiedToastAnimation
        ScriptAction {
            script: {
                copiedToast.opacity = 1
                copiedToast.lift = 0
            }
        }
        PauseAnimation { duration: 100 }
        NumberAnimation {
            target: copiedToast
            property: "lift"
            to: 10
            duration: 170
            easing.type: Easing.OutCubic
        }
        PauseAnimation { duration: 700 }
        NumberAnimation {
            target: copiedToast
            property: "opacity"
            to: 0
            duration: 220
            easing.type: Easing.OutCubic
        }
    }

    Shortcut {
        sequence: "Ctrl+C"
        context: Qt.WindowShortcut
        onActivated: root.copyCurrentOutput()
    }

    Shortcut {
        sequence: "Ctrl+V"
        context: Qt.WindowShortcut
        enabled: !root.converterOpen
        onActivated: root.engine.pasteValue(clipboardBridge.text())
    }

    Rectangle {
        id: menuDrawer
        visible: root.menuOpen
        z: 10
        anchors.left: parent.left
        anchors.top: titleBar.bottom
        anchors.bottom: parent.bottom
        width: root.metrics.menuWidth
        color: root.theme.windowBackground
        border.width: 1
        border.color: root.theme.windowBorder

        Column {
            anchors.fill: parent
            anchors.margins: 12
            spacing: 4
            Text {
                text: "Calculator"
                color: root.theme.secondaryText
                font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                font.pixelSize: 12
                bottomPadding: 8
            }
            Rectangle {
                width: parent.width
                height: 38
                radius: 5
                color: root.theme.functionHover
                Text { anchors.left: parent.left; anchors.leftMargin: 12; anchors.verticalCenter: parent.verticalCenter; text: "Standard"; color: root.theme.primaryText; font.pixelSize: 14 }
            }
            ListModel {
                id: futureModeModel
                ListElement { modeName: "Scientific" }
                ListElement { modeName: "Graphing" }
                ListElement { modeName: "Programmer" }
                ListElement { modeName: "Date calculation" }
                ListElement { modeName: "Converters" }
            }
            Repeater {
                model: futureModeModel
                delegate: Text {
                    required property string modeName
                    width: parent.width
                    height: 34
                    verticalAlignment: Text.AlignVCenter
                    leftPadding: 12
                    text: modeName
                    color: root.theme.disabledText
                    font.family: "Segoe UI, Segoe UI Variable, sans-serif"
                    font.pixelSize: 14
                }
            }
        }
    }

    MouseArea {
        visible: root.menuOpen
        z: 9
        anchors.fill: parent
        anchors.leftMargin: root.metrics.menuWidth
        anchors.topMargin: root.metrics.titleBarHeight
        onClicked: root.menuOpen = false
    }

    Keys.onPressed: function(event) {
        if (root.converterOpen
                || (event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            event.accepted = false
            return
        }
        const text = event.text
        if (/^[0-9]$/.test(text)) { root.engine.pressDigit(text); event.accepted = true }
        else if (text === "." || text === ",") { root.engine.pressDecimal(); event.accepted = true }
        else if (text === "+") { root.engine.pressOperator("+"); event.accepted = true }
        else if (text === "-") { root.engine.pressOperator("-"); event.accepted = true }
        else if (text === "*") { root.engine.pressOperator("*"); event.accepted = true }
        else if (text === "/") { root.engine.pressOperator("/"); event.accepted = true }
        else if (text === "%") { root.engine.pressPercent(); event.accepted = true }
        else if (event.key === Qt.Key_Enter || event.key === Qt.Key_Return || text === "=") { root.engine.pressEquals(); event.accepted = true }
        else if (event.key === Qt.Key_Backspace) { root.engine.pressBackspace(); event.accepted = true }
        else if (event.key === Qt.Key_Delete) { root.engine.pressClearEntry(); event.accepted = true }
        else if (event.key === Qt.Key_Escape) { root.engine.pressClear(); event.accepted = true }
    }
}
