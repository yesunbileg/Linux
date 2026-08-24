pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string stateFilePath: (Quickshell.env("HOME") || "") + "/.local/state/quickshell/caelestia/yesko-floating-lyrics.json"
    property bool detached
    property bool dragging
    property bool dragFromDashboard
    property bool resizing
    property bool transparentBackground: true
    property string screenName: ""
    property real windowX: 820
    property real windowY: 96
    property real windowWidth: 420
    property real windowHeight: 360
    property real proxyX: windowX
    property real proxyY: windowY
    property real screenWidth: 1920
    property real screenHeight: 1080
    property real dragOriginX
    property real dragOriginY
    property real dragPressX
    property real dragPressY
    property bool dragWasDetached
    property string dragPreviousScreen: ""
    property real dragPreviousX
    property real dragPreviousY
    property real resizePressX
    property real resizePressY
    property real resizeStartWidth
    property real resizeStartHeight

    function clamp(value: real, minimum: real, maximum: real): real {
        return Math.max(minimum, Math.min(value, maximum));
    }

    function finite(value: var, fallback: real, minimum: real, maximum: real): real {
        const number = Number(value);
        return Number.isFinite(number) ? clamp(number, minimum, maximum) : fallback;
    }

    function loadState(): void {
        const raw = stateFile.text();
        if (!raw)
            return;

        try {
            const state = JSON.parse(raw);
            detached = state.visible === true;
            screenName = typeof state.screen === "string" ? state.screen : "";
            if (typeof state.transparentBackground === "boolean")
                transparentBackground = state.transparentBackground;
            windowX = finite(state.x, windowX, 0, 32768);
            windowY = finite(state.y, windowY, 0, 32768);
            windowWidth = finite(state.width, windowWidth, 280, 32768);
            windowHeight = finite(state.height, windowHeight, 220, 32768);
        } catch (error) {
            console.warn(`FloatingLyrics: invalid state: ${error}`);
        }
    }

    function saveState(): void {
        stateFile.setText(JSON.stringify({
            visible: detached,
            screen: screenName,
            transparentBackground: transparentBackground,
            x: Math.round(windowX),
            y: Math.round(windowY),
            width: Math.round(windowWidth),
            height: Math.round(windowHeight)
        }, null, 2) + "\n");
    }

    function setTransparentBackground(enabled: bool): void {
        transparentBackground = enabled;
        saveState();
    }

    function rememberDragStart(originX: real, originY: real, pressX: real, pressY: real, width: real, height: real): void {
        dragWasDetached = detached;
        dragPreviousScreen = screenName;
        dragPreviousX = windowX;
        dragPreviousY = windowY;
        screenWidth = width;
        screenHeight = height;
        dragOriginX = originX;
        dragOriginY = originY;
        dragPressX = pressX;
        dragPressY = pressY;
        dragging = true;
    }

    function beginDashboardDrag(name: string, originX: real, originY: real, pressX: real, pressY: real, pointerX: real, pointerY: real, width: real, height: real): void {
        rememberDragStart(originX, originY, pressX, pressY, width, height);
        dragFromDashboard = true;
        screenName = name;
        moveDrag(pointerX, pointerY);
    }

    function beginWindowDrag(pressX: real, pressY: real, pointerX: real, pointerY: real, width: real, height: real): void {
        rememberDragStart(windowX, windowY, pressX, pressY, width, height);
        dragFromDashboard = false;
        moveDrag(pointerX, pointerY);
    }

    function beginResize(pressX: real, pressY: real, width: real, height: real): void {
        if (dragging)
            return;
        screenWidth = width;
        screenHeight = height;
        resizePressX = pressX;
        resizePressY = pressY;
        resizeStartWidth = windowWidth;
        resizeStartHeight = windowHeight;
        resizing = true;
    }

    function resizeTo(pointerX: real, pointerY: real): void {
        if (!resizing)
            return;

        const maxWidth = Math.max(280, screenWidth - windowX);
        const maxHeight = Math.max(220, screenHeight - windowY);
        windowWidth = clamp(resizeStartWidth + pointerX - resizePressX, 280, maxWidth);
        windowHeight = clamp(resizeStartHeight + pointerY - resizePressY, 220, maxHeight);
    }

    function endResize(): void {
        if (!resizing)
            return;
        resizing = false;
        saveState();
    }

    function cancelResize(): void {
        if (!resizing)
            return;
        resizing = false;
        windowWidth = resizeStartWidth;
        windowHeight = resizeStartHeight;
    }

    function moveDrag(pointerX: real, pointerY: real): void {
        if (!dragging)
            return;

        const x = dragOriginX + pointerX - dragPressX;
        const y = dragOriginY + pointerY - dragPressY;
        if (dragFromDashboard) {
            proxyX = x;
            proxyY = y;
        } else {
            windowX = x;
            windowY = y;
        }
    }

    function endDrag(): void {
        if (!dragging)
            return;
        if (dragFromDashboard) {
            windowX = clamp(proxyX, 0, Math.max(0, screenWidth - windowWidth));
            windowY = clamp(proxyY, 0, Math.max(0, screenHeight - windowHeight));
        } else {
            windowX = clamp(windowX, 0, Math.max(0, screenWidth - windowWidth));
            windowY = clamp(windowY, 0, Math.max(0, screenHeight - windowHeight));
        }
        dragging = false;
        dragFromDashboard = false;
        detached = true;
        saveState();
    }

    function cancelDrag(): void {
        if (!dragging)
            return;
        dragging = false;
        dragFromDashboard = false;
        detached = dragWasDetached;
        screenName = dragPreviousScreen;
        windowX = dragPreviousX;
        windowY = dragPreviousY;
    }

    function hide(): void {
        dragging = false;
        dragFromDashboard = false;
        resizing = false;
        detached = false;
        saveState();
    }

    Component.onCompleted: loadState()

    FileView {
        id: stateFile

        path: root.stateFilePath
        blockLoading: true
        atomicWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: root.loadState()
    }
}
