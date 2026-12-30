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

    function requestClose(): void {
        control.requestClose();
    }

    onVisibleChanged: {
        if (visible || WindowFactory.activeWindow !== win)
            return;
        requestClose();
        // Quickshell may already have hidden the window after an external close.
        // Keep the explicit close prompt accessible while a request is outstanding.
        if (WindowFactory.activeWindow === win)
            Qt.callLater(() => {
                if (WindowFactory.activeWindow === win)
                    win.visible = true;
            });
    }

    ControlCenter {
        id: control
        anchors.fill: parent
        backend: win.backend
        nState.screen: win.screen
        nState.isWindow: true
        onClose: WindowFactory.closeNow()
    }

    Component.onDestruction: WindowFactory.windowClosed(win)
    Behavior on color { CAnim {} }
}
