import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Wayland

Scope {
    id: root

    property var pendingFrames: ({})
    property bool announced: false

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: backdrop
            required property var modelData

            screen: modelData
            property bool frameReported: false
            WlrLayershell.namespace: "yesko-frozen-screenshot"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true
            color: "transparent"
            mask: Region {}

            Image {
                id: frozenFrame
                anchors.fill: parent
                source: "file://" + Quickshell.env("YESKO_FROZEN_IMAGE_DIR") + "/" + backdrop.modelData.name + ".png"
                fillMode: Image.Stretch
                cache: false
                asynchronous: false
                onStatusChanged: {
                    if (status === Image.Error)
                        console.warn("Could not load frozen screenshot for " + backdrop.modelData.name)
                }
            }

            Connections {
                target: frozenFrame.Window.window
                function onFrameSwapped() {
                    if (frozenFrame.status !== Image.Ready || backdrop.frameReported)
                        return
                    backdrop.frameReported = true
                    root.pendingFrames[backdrop.modelData.name] = true
                    if (!root.announced && Quickshell.screens.every(screen => root.pendingFrames[screen.name])) {
                        root.announced = true
                        console.log("FROZEN_BACKDROP_READY")
                    }
                }
            }
        }
    }
}
