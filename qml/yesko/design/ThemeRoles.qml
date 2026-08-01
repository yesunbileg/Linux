pragma Singleton

import QtQuick
import qs.services

QtObject {
    id: root

    readonly property color background: Colours.tPalette.m3surface
    readonly property color surface: Colours.palette.m3surface
    readonly property color surfaceLow: Colours.tPalette.m3surfaceContainerLow
    readonly property color surfaceContainer: Colours.tPalette.m3surfaceContainerHigh
    readonly property color surfaceHigh: Colours.tPalette.m3surfaceContainerHigh
    readonly property color surfaceHighest: Colours.tPalette.m3surfaceContainerHighest
    readonly property color textPrimary: Colours.palette.m3onSurface
    readonly property color textSecondary: Colours.palette.m3onSurfaceVariant
    readonly property color outline: Colours.palette.m3outline
    readonly property color outlineVariant: Colours.palette.m3outlineVariant
    readonly property color accent: Colours.palette.m3primary
    readonly property color accentContainer: Colours.palette.m3primaryContainer
    readonly property color onAccent: Colours.palette.m3onPrimary
    readonly property color onAccentContainer: Colours.palette.m3onPrimaryContainer
    readonly property color information: Colours.palette.m3secondary
    readonly property color informationContainer: Colours.palette.m3secondaryContainer
    readonly property color onInformationContainer: Colours.palette.m3onSecondaryContainer
    readonly property color error: Colours.palette.m3error
    readonly property color errorContainer: Colours.palette.m3errorContainer
    readonly property color onErrorContainer: Colours.palette.m3onErrorContainer

    readonly property bool darkTheme: relativeLuminance(surface) < 0.45
    readonly property color success: darkTheme ? "#5FD39A" : "#167A4B"
    readonly property color successContainer: darkTheme ? "#173D2C" : "#C8F4DC"
    readonly property color onSuccessContainer: darkTheme ? "#C8F4DC" : "#0A3A22"
    readonly property color warning: darkTheme ? "#FFC857" : "#8A5A00"
    readonly property color warningContainer: darkTheme ? "#493600" : "#FFE3A1"
    readonly property color onWarningContainer: darkTheme ? "#FFE3A1" : "#352100"

    readonly property color cardBorder: withAlpha(darkTheme ? "#FFFFFF" : "#000000", darkTheme ? 0.12 : 0.08)
    readonly property color cardTopHighlight: withAlpha("#FFFFFF", darkTheme ? 0.07 : 0.62)
    readonly property color cardBottomTint: darkTheme ? withAlpha("#000000", 0.10) : surfaceContainer
    readonly property color shadowCard: withAlpha("#000000", darkTheme ? 0.34 : 0.15)
    readonly property color shadowHero: withAlpha("#000000", darkTheme ? 0.38 : 0.18)
    readonly property color shadowFloating: withAlpha("#000000", darkTheme ? 0.44 : 0.22)
    readonly property color selectedGlow: withAlpha(accent, 0.14)
    readonly property color activeGlow: withAlpha(accent, 0.22)
    readonly property color warningGlow: withAlpha(warning, 0.15)
    readonly property color errorGlow: withAlpha(error, 0.13)

    function withAlpha(colour: color, alpha: real): color {
        return Qt.rgba(colour.r, colour.g, colour.b, Math.max(0, Math.min(1, alpha)));
    }

    function linearChannel(channel: real): real {
        return channel <= 0.04045 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4);
    }

    function relativeLuminance(colour: color): real {
        return 0.2126 * linearChannel(colour.r)
             + 0.7152 * linearChannel(colour.g)
             + 0.0722 * linearChannel(colour.b);
    }

    function contrastRatio(first: color, second: color): real {
        const a = relativeLuminance(first);
        const b = relativeLuminance(second);
        return (Math.max(a, b) + 0.05) / (Math.min(a, b) + 0.05);
    }
}
