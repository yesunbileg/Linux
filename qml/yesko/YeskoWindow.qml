import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.yesko.design

FloatingWindow {
    id: win
    property alias currentPage: control.nState.currentPageIdx
    property var backend: WindowFactory.backend

    color: Colours.tPalette.m3surface
    surfaceFormat.opaque: false
    implicitWidth: control.implicitWidth
    implicitHeight: control.implicitHeight
    minimumSize.width: DesignMetrics.minimumWindowWidth
    minimumSize.height: DesignMetrics.minimumWindowHeight
    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name
    title: "YESKO Control Center — " + PageRegistry.pages[control.nState.currentPageIdx].label

    function requestClose(): void { control.requestClose(); }

    onVisibleChanged: {
        if (!visible)
            destroy();
    }

    ControlCenter {
        id: control
        anchors.fill: parent
        backend: win.backend
        nState.screen: win.screen
        nState.isWindow: true
        onClose: win.requestClose()
    }

    Component.onDestruction: WindowFactory.windowClosed(win)
    Behavior on color { CAnim {} }
}
