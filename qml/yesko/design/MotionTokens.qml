pragma Singleton

import QtQuick

QtObject {
    id: root

    property bool reducedMotion: false

    readonly property int hoverMinimum: 90
    readonly property int hoverPreferred: 110
    readonly property int hoverMaximum: 120
    readonly property int pressMinimum: 60
    readonly property int pressPreferred: 70
    readonly property int pressMaximum: 80
    readonly property int releaseMinimum: 120
    readonly property int releasePreferred: 140
    readonly property int releaseMaximum: 160
    readonly property int pagePreferred: 180
    readonly property int pageReduced: 100
    readonly property int dialogMinimum: 160
    readonly property int dialogMaximum: 180
    readonly property int drawerMinimum: 180
    readonly property int drawerMaximum: 220
    readonly property int toggleMinimum: 140
    readonly property int toggleMaximum: 180
    readonly property int successHold: 700
    readonly property int taskSuccessHold: 2500

    readonly property real pressedScale: 0.98
    readonly property int pageOffset: 12
    readonly property int hoverLift: 2
    readonly property real dialogStartScale: 0.98

    readonly property int easingStandard: Easing.OutCubic
    readonly property int easingEmphasized: Easing.InOutCubic
    readonly property int easingLinear: Easing.Linear

    function duration(normalDuration: int): int {
        return reducedMotion ? Math.min(pageReduced, normalDuration) : normalDuration;
    }

    function translation(normalDistance: real): real {
        return reducedMotion ? 0 : normalDistance;
    }

    function scaleValue(normalScale: real): real {
        return reducedMotion ? 1 : normalScale;
    }
}
