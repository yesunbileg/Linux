import QtQuick
import qs.modules.yesko.design

Item {
    id: root

    default property alias content: contentItem.data
    property int depthLevel: 1
    property real panelRadius: DesignMetrics.radiusMainPanel
    property color panelColor: ThemeRoles.surfaceHigh
    property color borderColor: ThemeRoles.cardBorder
    property int contentPadding: DesignMetrics.space20
    property bool selected: false
    property bool active: false
    property bool warning: false
    property bool error: false
    property bool clipContent: false

    implicitWidth: 320
    implicitHeight: 180

    readonly property int shadowOffsetY: depthLevel >= 3 ? DesignMetrics.depthFloatingOffsetY
                                                        : depthLevel === 2 ? DesignMetrics.depthHeroOffsetY
                                                                           : DesignMetrics.depthCardOffsetY
    readonly property int shadowBlur: depthLevel >= 3 ? DesignMetrics.depthFloatingBlur
                                                     : depthLevel === 2 ? DesignMetrics.depthHeroBlur
                                                                        : DesignMetrics.depthCardBlur
    readonly property color shadowColour: depthLevel >= 3 ? ThemeRoles.shadowFloating
                                                         : depthLevel === 2 ? ThemeRoles.shadowHero
                                                                            : ThemeRoles.shadowCard
    readonly property color glowColour: error ? ThemeRoles.errorGlow
                                              : warning ? ThemeRoles.warningGlow
                                                        : active ? ThemeRoles.activeGlow
                                                                 : selected ? ThemeRoles.selectedGlow
                                                                            : "transparent"

    Rectangle {
        id: shadow
        anchors.fill: body
        anchors.topMargin: root.shadowOffsetY
        radius: root.panelRadius
        color: root.shadowColour
        opacity: 0.78
        scale: 0.985
    }

    Rectangle {
        id: glow
        anchors.fill: body
        anchors.margins: -DesignMetrics.space8
        radius: root.panelRadius + DesignMetrics.space8
        color: root.glowColour
        visible: root.glowColour.a > 0
    }

    Rectangle {
        id: body
        anchors.fill: parent
        radius: root.panelRadius
        color: root.panelColor
        border.width: 1
        border.color: root.borderColor
        clip: root.clipContent

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Math.max(1, parent.height * 0.46)
            radius: parent.radius
            color: ThemeRoles.cardTopHighlight
            opacity: 0.55
        }

        Item {
            id: contentItem
            anchors.fill: parent
            anchors.margins: root.contentPadding
        }
    }
}
