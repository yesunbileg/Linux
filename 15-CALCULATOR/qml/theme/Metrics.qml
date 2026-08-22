import QtQml

QtObject {
    // Calibration contract. These are logical Qt pixels; reference captures can
    // tune them without changing the component structure.
    readonly property int windowWidth: 360
    readonly property int windowHeight: 600
    readonly property int minimumWidth: 320
    readonly property int minimumHeight: 520
    readonly property int rightMargin: 16
    readonly property int topMargin: 16

    readonly property int titleBarHeight: 42
    readonly property int contentMargin: 12
    readonly property int modeBarHeight: 44
    readonly property int displayHeight: 92
    readonly property int memoryBarHeight: 36
    readonly property int buttonHeight: 58
    readonly property int buttonGap: 5
    readonly property int buttonRadius: 7
    readonly property int windowRadius: 9
    readonly property int menuWidth: 232

    readonly property int titleFontSize: 14
    readonly property int modeFontSize: 16
    readonly property int buttonFontSize: 18
    readonly property int memoryFontSize: 12
    readonly property int displayFontSize: 42
    readonly property int expressionFontSize: 12
}
