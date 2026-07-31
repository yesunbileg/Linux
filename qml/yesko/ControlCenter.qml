import QtQuick
import Caelestia.Blobs
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus as NexusModule
import qs.modules.yesko.components

Item {
    id: root

    readonly property NexusModule.NexusState nState: NexusModule.NexusState {
        id: nState
        onClose: root.close()
    }
    readonly property Backend backend: Backend { id: backend }
    property color blobColour: Colours.tPalette.m3surfaceContainerLow
    signal close

    implicitWidth: implicitHeight * Tokens.sizes.nexus.ratio
    implicitHeight: nState.screen.height * Tokens.sizes.nexus.heightMult

    TapHandler { onTapped: root.focus = true }

    BlobGroup {
        id: blobGroup
        smoothing: root.Tokens.rounding.medium
        color: root.blobColour
    }

    BlobInvertedRect {
        anchors.fill: parent
        group: blobGroup
        opacity: root.blobColour.a
        radius: Tokens.rounding.large
        borderLeft: nav.width + nav.anchors.margins * 2
        borderRight: Tokens.padding.medium
        borderTop: Tokens.padding.medium
        borderBottom: Tokens.padding.medium
    }

    BlobRect {
        id: closeRect
        anchors.right: parent.right
        anchors.top: parent.top
        group: blobGroup
        opacity: root.blobColour.a
        radius: Tokens.rounding.medium
        implicitWidth: closeButton.implicitWidth + Tokens.padding.extraSmall * 2
        implicitHeight: closeButton.implicitHeight + Tokens.padding.extraSmall
    }

    IconButton {
        id: closeButton
        anchors.centerIn: closeRect
        icon: "close"
        type: IconButton.Text
        label.fill: 0
        inactiveOnColour: hovered ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        stateLayer.opacity: 0
        onClicked: root.close()
        label.scale: pressed ? 0.8 : 1
        Behavior on label.scale { Anim {} }
    }

    NavPane {
        id: nav
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: Tokens.padding.large
        nState: nState
        width: Math.min(Tokens.sizes.nexus.maxNavWidth, Math.round(root.width / 3))
    }

    Pages {
        anchors.left: nav.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: nav.anchors.margins + anchors.margins
        anchors.margins: Tokens.padding.extraLarge
        nState: nState
        backend: backend
    }

    AuthDialog {
        backend: backend
    }

    Behavior on blobColour { CAnim {} }
}
