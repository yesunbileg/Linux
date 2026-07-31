pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root
    property var activeWindow: null
    readonly property bool isOpen: activeWindow !== null

    function open(): void {
        if (activeWindow) {
            return;
        }
        activeWindow = component.createObject(dummy);
    }

    function close(): void {
        if (activeWindow)
            activeWindow.destroy();
    }

    function toggle(): void {
        if (activeWindow)
            close();
        else
            open();
    }

    function openPage(index: int): void {
        open();
        if (activeWindow && index >= 0 && index < PageRegistry.pages.length)
            activeWindow.currentPage = index;
    }

    function windowClosed(window: var): void {
        if (activeWindow === window)
            activeWindow = null;
    }

    QtObject { id: dummy }
    Component { id: component; YeskoWindow {} }
}
