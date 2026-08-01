import QtQuick
import Quickshell
import Caelestia.Config
import qs.components
import qs.services

FloatingWindow {
    id: win
    property alias currentPage: control.nState.currentPageIdx
    property var backend: WindowFactory.backend

    color: Colours.tPalette.m3surface
    surfaceFormat.opaque: false
    implicitWidth: control.implicitWidth
    implicitHeight: control.implicitHeight
    minimumSize.width: contentItem.Tokens.sizes.nexus.minWidth
    minimumSize.height: contentItem.Tokens.sizes.nexus.minHeight
    contentItem.Config.screen: screen.name
    contentItem.Tokens.screen: screen.name
    title: "YESKO Control Center — " + PageRegistry.pages[control.nState.currentPageIdx].label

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
        onClose: win.destroy()
    }

    Component.onDestruction: WindowFactory.windowClosed(win)
    Behavior on color { CAnim {} }
}
