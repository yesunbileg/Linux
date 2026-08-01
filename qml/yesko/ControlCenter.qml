import QtQuick
import QtQuick.Layouts
import Caelestia.Blobs
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus as NexusModule
import qs.modules.nexus.common
import qs.modules.yesko.components

Item {
    id: root

    required property var backend
    property bool closeConfirmVisible

    readonly property NexusModule.NexusState nState: NexusModule.NexusState {
        id: nState
        onClose: root.requestClose()
    }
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
        onClicked: root.requestClose()
        label.scale: pressed ? 0.8 : 1
        Behavior on label.scale { Anim {} }
    }

    ConnectedRect {
        visible: root.backend.busy
        anchors.right: closeRect.left
        anchors.rightMargin: Tokens.spacing.small
        anchors.top: parent.top
        implicitWidth: taskText.implicitWidth + cancelTask.implicitWidth + Tokens.padding.large
        implicitHeight: Math.max(taskText.implicitHeight, cancelTask.implicitHeight) + Tokens.padding.small
        RowLayout {
            anchors.fill: parent
            anchors.margins: Tokens.padding.small
            MaterialIcon { text: "pending_actions"; color: Colours.palette.m3primary }
            StyledText { id: taskText; text: root.backend.busy ? root.backend.operationLabel + " · " + (root.backend.operationProgress >= 0 ? Math.round(root.backend.operationProgress) + "%" : (root.backend.taskStage || "running")) + " · started " + root.backend.operationStartedAt : (root.backend.taskState === "success" ? "Done ✓" : root.backend.taskState === "error" ? "Action failed" : "Task cancelled"); color: root.backend.taskState === "error" ? Colours.palette.m3error : Colours.palette.m3onSurface; elide: Text.ElideRight; Layout.maximumWidth: 330 }
        TextButton { id: cancelTask; visible: root.backend.busy && root.backend.taskCancellable; text: "Stop task"; type: TextButton.Text; onClicked: root.backend.cancelCurrent() }
        }
    }

    ConnectedRect {
        visible: !root.backend.busy && root.backend.toastMessage.length > 0
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        implicitWidth: toastText.implicitWidth + Tokens.padding.large
        implicitHeight: toastText.implicitHeight + Tokens.padding.medium
        StyledText { id: toastText; anchors.centerIn: parent; text: root.backend.toastMessage; color: Colours.palette.m3onSurface }
    }

    NavPane {
        id: nav
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: Tokens.padding.large
        nState: nState
        backend: root.backend
        reducedMotion: root.backend.snapshotData.ui_preferences?.reduced_motion === true
        width: Math.min(280, Math.max(220, Math.round(root.width * 0.26)))
    }

    Pages {
        anchors.left: nav.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: nav.anchors.margins + anchors.margins
        anchors.margins: Tokens.padding.extraLarge
        nState: nState
        backend: root.backend
    }

    AuthDialog {
        backend: root.backend
    }

    CloseTaskDialog {
        backend: root.backend
        visible: root.closeConfirmVisible
        onContinueTask: {
            root.closeConfirmVisible = false;
            WindowFactory.hideForTask();
        }
        onStopAndClose: {
            root.closeConfirmVisible = false;
            root.backend.cancelCurrent();
            WindowFactory.close();
        }
    }

    ConfirmationDialog {
        backend: root.backend
        visible: root.backend.confirmationVisible
    }

    Behavior on blobColour { CAnim {} }

    function requestClose(): void {
        if (root.backend.busy)
            root.closeConfirmVisible = true;
        else
            WindowFactory.close();
    }
}
