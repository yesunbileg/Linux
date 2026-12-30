pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.components.containers
import qs.components.misc
import qs.services

Scope {
    LazyLoader {
        id: root

        property bool freeze
        property bool closing
        property bool clipboardOnly
        property string frozenFrameDir
        property string ocrImagePath
        readonly property string frozenCropProgram: "/mnt/work/Code/Linux/core/cli/scripts/capture-frozen-region"

        Variants {
            model: Screens.screens

            StyledWindow {
                id: win

                required property ShellScreen modelData

                screen: modelData
                name: "area-picker"
                WlrLayershell.exclusionMode: ExclusionMode.Ignore
                WlrLayershell.layer: WlrLayer.Overlay
                WlrLayershell.keyboardFocus: root.closing ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
                mask: root.closing ? empty : null

                anchors.top: true
                anchors.bottom: true
                anchors.left: true
                anchors.right: true

                Region {
                    id: empty
                }

                Picker {
                    loader: root
                    screen: win.modelData
                }
            }
        }
    }

    IpcHandler {
        function open(): void {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = false;
            root.closing = false;
            root.clipboardOnly = false;
            root.activeAsync = true;
        }

        function openFreeze(): void {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = true;
            root.closing = false;
            root.clipboardOnly = false;
            root.activeAsync = true;
        }

        function openClip(): void {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = false;
            root.closing = false;
            root.clipboardOnly = true;
            root.activeAsync = true;
        }

        function openFreezeClip(): void {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = true;
            root.closing = false;
            root.clipboardOnly = true;
            root.activeAsync = true;
        }

        // File-backed freeze: no second compositor capture.
        function openFrozenFrameClip(directory: string): void {
            if (root.activeAsync || root.active || !directory)
                return;
            root.frozenFrameDir = directory;
            root.ocrImagePath = "";
            root.freeze = true;
            root.closing = false;
            root.clipboardOnly = true;
            root.activeAsync = true;
        }

        // Native frozen picker for OCR: saves PNG to outputPath without touching clipboard.
        function openFreezeOcr(outputPath: string): void {
            if (root.activeAsync || root.active || !outputPath)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = outputPath;
            root.freeze = true;
            root.closing = false;
            root.clipboardOnly = false;
            root.activeAsync = true;
        }

        target: "picker"
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshot"
        description: "Open screenshot tool"
        onPressed: {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = false;
            root.closing = false;
            root.clipboardOnly = false;
            root.activeAsync = true;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshotFreeze"
        description: "Open screenshot tool (freeze mode)"
        onPressed: {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = true;
            root.closing = false;
            root.clipboardOnly = false;
            root.activeAsync = true;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshotClip"
        description: "Open screenshot tool (clipboard)"
        onPressed: {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = false;
            root.closing = false;
            root.clipboardOnly = true;
            root.activeAsync = true;
        }
    }

    // qmllint disable unresolved-type
    CustomShortcut {
        // qmllint enable unresolved-type
        name: "screenshotFreezeClip"
        description: "Open screenshot tool (freeze mode, clipboard)"
        onPressed: {
            if (root.frozenFrameDir && root.activeAsync)
                return;
            root.frozenFrameDir = "";
            root.ocrImagePath = "";
            root.freeze = true;
            root.closing = false;
            root.clipboardOnly = true;
            root.activeAsync = true;
        }
    }
}
