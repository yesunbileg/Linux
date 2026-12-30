import QtQuick
import QtQuick.Controls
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
    readonly property bool inputPageActive: nState.currentPageIdx === PageRegistry.indexFor("input")
    readonly property bool inputRootPageActive: inputPageActive && nState.subPageIdxStack.length === 0

    readonly property NexusModule.NexusState nState: NexusModule.NexusState {
        id: nState
        onClose: root.requestClose()
    }
    property color blobColour: Colours.tPalette.m3surfaceContainerLow
    signal close

    function compactTaskTitle(): string {
        const names = {
            updates: root.backend.operationCritical ? "Restoring" : "Updating",
            backup: "Backing up",
            touchpad: root.backend.taskStage === "record_shortcut" ? "Recording shortcut" : "Applying input",
            network: "Applying DNS",
            battery: "Applying power",
            macros: "Recording macro"
        };
        return names[root.backend.operationModule] ?? "Working";
    }

    function compactTaskProgress(): string {
        if (root.backend.operationProgressReliable && root.backend.operationProgress >= 0)
            return Math.round(root.backend.operationProgress) + "%";
        if (root.backend.operationStepTotal > 0)
            return root.backend.operationStep + "/" + root.backend.operationStepTotal;
        return "";
    }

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

    BlobRect {
        id: sensitivityDockRect
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: (nav.width + nav.anchors.margins * 2) / 2
        group: blobGroup
        opacity: root.inputRootPageActive ? root.blobColour.a : 0
        radius: Tokens.rounding.large
        implicitWidth: root.inputRootPageActive ? sensitivityDock.implicitWidth + Tokens.padding.large * 2 : 0
        implicitHeight: root.inputRootPageActive ? sensitivityDock.implicitHeight + Tokens.padding.large * 2 : 0
        Behavior on implicitWidth { Anim {} }
        Behavior on implicitHeight { Anim {} }
        Behavior on opacity { Anim {} }
    }

    BlobRect {
        id: taskDockRect
        z: 2
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.horizontalCenterOffset: (nav.width + nav.anchors.margins * 2) / 2
        group: blobGroup
        opacity: root.backend.busy ? root.blobColour.a : 0
        radius: Tokens.rounding.large
        implicitWidth: root.backend.busy ? Math.min(420, taskDockRow.implicitWidth + Tokens.padding.large * 2) : 0
        implicitHeight: root.backend.busy ? taskDockRow.implicitHeight + Tokens.padding.small * 2 : 0
        Behavior on implicitWidth { Anim {} }
        Behavior on implicitHeight { Anim {} }
        Behavior on opacity { Anim {} }

        RowLayout {
            id: taskDockRow
            anchors.centerIn: parent
            visible: root.backend.busy
            spacing: Tokens.spacing.small

            MaterialIcon {
                text: root.backend.operationProgressReliable ? "hourglass_top" : "progress_activity"
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.small
            }
            StyledText {
                text: root.compactTaskTitle()
                font: Tokens.font.label.large
                color: Colours.palette.m3onSurface
            }
            StyledText {
                visible: text.length > 0
                text: root.compactTaskProgress()
                font: Tokens.font.label.medium
                color: Colours.palette.m3primary
            }
            TextButton {
                visible: root.backend.operationCancellable
                text: "Stop"
                type: TextButton.Text
                activeFocusOnTab: visible
                Accessible.name: "Stop current task"
                onClicked: root.backend.cancelCurrent()
            }
        }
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

    NavPane {
        id: nav
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: Tokens.padding.large
        nState: nState
        backend: root.backend
        width: Math.min(Tokens.sizes.nexus.maxNavWidth, Math.round(root.width / 3))
    }

    Pages {
        anchors.left: nav.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: nav.anchors.margins + anchors.margins
        anchors.margins: Tokens.padding.extraLarge
        anchors.topMargin: Tokens.padding.extraLarge
        anchors.bottomMargin: root.inputRootPageActive
            ? sensitivityDockRect.implicitHeight + Tokens.padding.extraLarge
            : Tokens.padding.extraLarge
        nState: nState
        backend: root.backend
    }

    SensitivityDock {
        id: sensitivityDock
        anchors.centerIn: sensitivityDockRect
        backend: root.backend
        visible: root.inputRootPageActive
    }

    AuthDialog {
        backend: root.backend
    }

    CloseTaskDialog {
        backend: root.backend
        visible: root.closeConfirmVisible
        onBack: root.closeConfirmVisible = false
        onContinueTask: {
            root.closeConfirmVisible = false;
            if (!root.backend.authVisible && !root.backend.confirmationVisible)
                WindowFactory.hideForTask();
        }
        onStopAndClose: {
            root.closeConfirmVisible = false;
            if (root.backend.authVisible || root.backend.confirmationVisible
                    || (root.backend.operationCancellable && !root.backend.operationCritical)) {
                root.backend.cancelCurrent();
                root.close();
            } else if (!root.backend.busy) {
                root.close();
            }
        }
    }

    ConfirmationDialog {
        backend: root.backend
        visible: root.backend.confirmationVisible
    }

    Behavior on blobColour { CAnim {} }

    function requestClose(): void {
        if (root.backend.busy || root.backend.authVisible || root.backend.confirmationVisible)
            root.closeConfirmVisible = true;
        else
            root.close();
    }

}
