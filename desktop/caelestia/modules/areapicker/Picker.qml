pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Caelestia
import Caelestia.I18n
import qs.components
import qs.components.effects
import qs.services

MouseArea {
    id: root

    required property LazyLoader loader
    required property ShellScreen screen

    property bool onClient
    readonly property bool hasFrozenFrame: !!loader.frozenFrameDir
    readonly property string frozenSource: hasFrozenFrame ? loader.frozenFrameDir + "/" + screen.name + ".png" : ""
    property string cropOutput

    property real realBorderWidth: onClient ? (Hypr.options["general:border_size"] ?? 1) : 2
    property real realRounding: onClient ? (Hypr.options["decoration:rounding"] ?? 0) : 0

    property real ssx
    property real ssy

    property real sx: 0
    property real sy: 0
    property real ex: screen.width
    property real ey: screen.height

    property real rsx: Math.min(sx, ex)
    property real rsy: Math.min(sy, ey)
    property real sw: Math.abs(sx - ex)
    property real sh: Math.abs(sy - ey)

    property list<var> clients: []
    property bool dragging: false

    // The shell's event-socket model can be empty or stale; fetch complete
    // Hyprland IPC geometry on open. Frozen frames use their own snapshot.
    Process {
        id: geometryProcess
        running: true
        command: root.hasFrozenFrame
            ? [root.loader.frozenCropProgram, "--window-rects", root.loader.frozenFrameDir]
            : [root.loader.frozenCropProgram, "--window-rects"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text);
                    root.clients = data[root.screen.name] ?? [];
                    if (!root.pressed)
                        root.checkClientRects(root.mouseX, root.mouseY);
                } catch (error) {
                    console.warn("Screenshot geometry unavailable: " + error);
                }
            }
        }
        onExited: (code, status) => {
            if (code !== 0 || status !== 0)
                console.warn("Screenshot geometry process failed: " + code);
        }
    }

    function checkClientRects(x: real, y: real): bool {
        onClient = false;
        for (const ipc of clients) {
            if (!ipc?.at || !ipc?.size)
                continue;
            const cx = Math.max(0, ipc.at[0] - screen.x);
            const cy = Math.max(0, ipc.at[1] - screen.y);
            const right = Math.min(screen.width, ipc.at[0] + ipc.size[0] - screen.x);
            const bottom = Math.min(screen.height, ipc.at[1] + ipc.size[1] - screen.y);
            if (right > cx && bottom > cy && cx <= x && cy <= y && right > x && bottom > y) {
                onClient = true;
                sx = cx;
                sy = cy;
                ex = right;
                ey = bottom;
                return true;
            }
        }
        return false;
    }

    function finishSave(path: string): void {
        if (root.loader.ocrImagePath) {
            const target = root.loader.ocrImagePath;
            root.loader.ocrImagePath = "";
            Quickshell.execDetached(["mv", "-f", path, target]);
            closeAnim.start();
            return;
        }
        if (root.loader.clipboardOnly) {
            Quickshell.execDetached(["sh", "-c", "wl-copy --type image/png < " + path]);
            Quickshell.execDetached(["notify-send", "-a", "caelestia-cli", "-i", path, Tr.tr("Screenshot taken"), Tr.tr("Screenshot copied to clipboard")]);
        } else {
            Quickshell.execDetached(["swappy", "-f", path]);
        }
        closeAnim.start();
    }

    function save(): void {
        const path = "/tmp/caelestia-picker-" + Quickshell.processId + "-" + Date.now() + ".png";
        if (hasFrozenFrame) {
            if (cropProcess.running || screencopy.item?.status !== Image.Ready)
                return;
            const x = Math.ceil(Math.min(sx, ex));
            const y = Math.ceil(Math.min(sy, ey));
            const w = Math.floor(Math.abs(sx - ex));
            const h = Math.floor(Math.abs(sy - ey));
            if (w <= 0 || h <= 0)
                return;
            cropOutput = path;
            cropProcess.command = [root.loader.frozenCropProgram, "--crop", frozenSource, path,
                String(screen.width), String(screen.height), String(x), String(y), String(w), String(h)];
            cropProcess.running = true;
            return;
        }
        CUtils.saveItem(screencopy, Qt.resolvedUrl(path), Qt.rect(Math.ceil(Math.min(sx, ex)), Math.ceil(Math.min(sy, ey)), Math.floor(Math.abs(sx - ex)), Math.floor(Math.abs(sy - ey))), result => root.finishSave(result));
    }

    Process {
        id: cropProcess
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && exitStatus === 0)
                root.finishSave(root.cropOutput);
            else {
                console.warn("Frozen screenshot crop failed: " + exitCode);
                Quickshell.execDetached(["notify-send", "-a", "caelestia-cli", "Screenshot failed", "Could not crop frozen frame"]);
            }
        }
    }

    anchors.fill: parent
    opacity: 0
    hoverEnabled: true
    cursorShape: Qt.CrossCursor

    Component.onCompleted: {
        Hypr.extras.refreshOptions();

        opacity = 1;
        sx = screen.width / 2 - 100;
        sy = screen.height / 2 - 100;
        ex = screen.width / 2 + 100;
        ey = screen.height / 2 + 100;
    }

    onPressed: event => {
        dragging = false;
        ssx = event.x;
        ssy = event.y;
        checkClientRects(event.x, event.y);
    }

    onReleased: event => {
        if (closeAnim.running || root.loader.closing || cropProcess.running)
            return;
        if (!dragging && !checkClientRects(event.x, event.y))
            return;
        if (dragging && (Math.abs(sx - ex) < 1 || Math.abs(sy - ey) < 1))
            return;

        if (root.loader.freeze) {
            save();
        } else {
            overlay.visible = border.visible = false;
            screencopy.visible = false;
            screencopy.active = true;
        }
    }

    onPositionChanged: event => {
        const x = event.x;
        const y = event.y;

        if (pressed) {
            if (!dragging && Math.hypot(x - ssx, y - ssy) < 4)
                return;
            dragging = true;
            onClient = false;
            sx = ssx;
            sy = ssy;
            ex = x;
            ey = y;
        } else {
            checkClientRects(x, y);
        }
    }

    focus: true
    Keys.onEscapePressed: { if (!cropProcess.running) closeAnim.start(); }

    SequentialAnimation {
        id: closeAnim

        PropertyAction {
            target: root.loader
            property: "closing"
            value: true
        }
        ParallelAnimation {
            Anim {
                target: root
                property: "opacity"
                to: 0
                type: Anim.StandardLarge
            }
            Anim {
                target: root
                properties: "rsx,rsy"
                to: 0
            }
            Anim {
                target: root
                property: "sw"
                to: root.screen.width
            }
            Anim {
                target: root
                property: "sh"
                to: root.screen.height
            }
        }
        PropertyAction {
            target: root.loader
            property: "activeAsync"
            value: false
        }
    }

    Process {
        running: true
        command: ["hyprctl", "cursorpos", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                const pos = JSON.parse(text);
                if (!root.pressed) root.checkClientRects(pos.x - root.screen.x, pos.y - root.screen.y);
            }
        }
    }

    Loader {
        id: screencopy

        asynchronous: true
        anchors.fill: parent

        active: root.loader.freeze

        sourceComponent: root.hasFrozenFrame ? frozenImageComponent : liveCaptureComponent
    }

    Component {
        id: frozenImageComponent
        Image {
            source: "file://" + root.frozenSource
            fillMode: Image.Stretch
            cache: false
            asynchronous: false
            onStatusChanged: if (status === Image.Error) console.warn("Failed to load frozen screenshot: " + root.frozenSource)
        }
    }

    Component {
        id: liveCaptureComponent
        ScreencopyView {
            captureSource: root.screen

            onHasContentChanged: {
                if (hasContent && !root.loader.freeze) {
                    overlay.visible = border.visible = true;
                    root.save();
                }
            }
        }
    }

    StyledRect {
        id: overlay

        anchors.fill: parent
        color: Colours.palette.m3secondaryContainer
        opacity: 0.3

        layer.enabled: true
        layer.effect: Mask {
            maskSource: selectionWrapper
            maskInverted: true
        }
    }

    Item {
        id: selectionWrapper

        anchors.fill: parent
        layer.enabled: true
        visible: false

        Rectangle {
            id: selectionRect

            radius: root.realRounding
            x: root.rsx
            y: root.rsy
            implicitWidth: root.sw
            implicitHeight: root.sh
        }
    }

    Rectangle {
        id: border

        color: "transparent"
        radius: root.realRounding > 0 ? root.realRounding + root.realBorderWidth : 0
        border.width: root.realBorderWidth
        border.color: Colours.palette.m3primary

        x: selectionRect.x - root.realBorderWidth
        y: selectionRect.y - root.realBorderWidth
        implicitWidth: selectionRect.implicitWidth + root.realBorderWidth * 2
        implicitHeight: selectionRect.implicitHeight + root.realBorderWidth * 2

        Behavior on border.color {
            CAnim {}
        }
    }

    Behavior on opacity {
        Anim {
            type: Anim.StandardLarge
        }
    }

    Behavior on rsx {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on rsy {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sw {
        enabled: !root.pressed

        Anim {}
    }

    Behavior on sh {
        enabled: !root.pressed

        Anim {}
    }
}
