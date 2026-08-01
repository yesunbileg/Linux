pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root
    property var activeWindow: null
    readonly property Backend backend: Backend { id: backend }
    property bool reopenOnFinish
    readonly property bool isOpen: activeWindow !== null

    function open(autoOpen = false): void {
        if (activeWindow)
            return;
        if (!autoOpen)
            reopenOnFinish = false;
        if (!backend.busy)
            backend.refreshSnapshot();
        activeWindow = component.createObject(dummy);
    }

    function close(): void {
        if (!activeWindow)
            return;
        if (typeof activeWindow.requestClose === "function")
            activeWindow.requestClose();
        else
            forceClose();
    }

    function forceClose(): void {
        if (activeWindow)
            activeWindow.destroy();
    }

    function hideForTask(): void {
        reopenOnFinish = backend.busy;
        forceClose();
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

    Connections {
        target: root.backend
        function onOperationFinished(): void {
            if (root.reopenOnFinish) {
                root.reopenOnFinish = false;
                root.open(true);
            }
        }
    }

    QtObject { id: dummy }
    Component { id: component; YeskoWindow { backend: root.backend } }
}
