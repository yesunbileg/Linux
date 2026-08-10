pragma Singleton

import QtQuick
import Quickshell

Singleton {
    id: root

    property var activeWindow: null

    function open(backend: var): void {
        if (root.activeWindow)
            return;
        root.activeWindow = component.createObject(dummy, { backend: backend });
    }

    function close(): void {
        if (!root.activeWindow)
            return;
        const window = root.activeWindow;
        root.activeWindow = null;
        window.closeFromFactory = true;
        window.destroy();
    }

    function windowClosed(window: var): void {
        if (root.activeWindow === window)
            root.activeWindow = null;
    }

    QtObject { id: dummy }
    Component { id: component; LyricsWindow {} }
}
