pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.components.containers
import qs.services

// This is only the old Caelestia surface host. The Lyrics panel, drag proxy,
// state service, and library menu remain copied from the original custom
// implementation without a visual rewrite.
Scope {
    Variants {
        model: Screens.screens

        StyledWindow {
            id: win

            required property ShellScreen modelData

            screen: modelData
            name: "yesko-lyrics"
            WlrLayershell.exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            anchors.top: true
            anchors.bottom: true
            anchors.left: true
            anchors.right: true

            mask: panel.visible ? panelRegion : proxy.visible ? proxyRegion : emptyRegion

            Region { id: emptyRegion }

            Region {
                id: panelRegion
                x: panel.x
                y: panel.y
                width: panel.width
                height: panel.height
            }

            Region {
                id: proxyRegion
                x: proxy.x
                y: proxy.y
                width: proxy.width
                height: proxy.height
            }

            FloatingLyricsPanel {
                id: panel
                screen: win.modelData
                screenXOffset: 0
                screenYOffset: 0
                z: 100
            }

            FloatingLyricsDragProxy {
                id: proxy
                screen: win.modelData
                screenXOffset: 0
                screenYOffset: 0
                z: 101
            }
        }
    }
}
