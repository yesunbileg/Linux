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
    readonly property bool inputPageActive: nState.currentPageIdx === 1
    readonly property bool inputRootPageActive: inputPageActive && nState.subPageIdxStack.length === 0
    readonly property bool powerPageActive: nState.currentPageIdx === 3 && nState.subPageIdxStack.length === 0
    readonly property var powerData: backend.moduleData("battery")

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

    BlobRect {
        id: sensitivityDockRect

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        group: blobGroup
        opacity: root.inputPageActive ? root.blobColour.a : 0
        radius: Tokens.rounding.extraLarge
        implicitWidth: root.inputPageActive ? sensitivityDock.implicitWidth + Tokens.padding.large * 2 : 0
        implicitHeight: root.inputPageActive ? sensitivityDock.implicitHeight + Tokens.padding.large * 2 : 0
    }

    BlobRect {
        id: addHotkeyDockRect

        anchors.right: parent.right
        anchors.bottom: parent.bottom
        group: blobGroup
        opacity: root.inputRootPageActive ? root.blobColour.a : 0
        radius: Tokens.rounding.large
        implicitWidth: root.inputRootPageActive ? addHotkeyButton.implicitWidth + Tokens.padding.large * 2 : 0
        implicitHeight: root.inputRootPageActive ? addHotkeyButton.implicitHeight + Tokens.padding.large * 2 : 0

        Behavior on implicitWidth { Anim {} }
        Behavior on implicitHeight { Anim {} }
        Behavior on opacity { Anim {} }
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
            StyledText { id: taskText; text: root.backend.busy ? root.backend.operationLabel + " · " + (root.backend.operationProgressReliable ? Math.round(root.backend.operationProgress) + "%" : (root.backend.operationStepTotal > 0 ? "Step " + root.backend.operationStep + " / " + root.backend.operationStepTotal : (root.backend.taskStage || "running"))) + " · started " + root.backend.operationStartedAt : (root.backend.taskState === "success" ? "Done ✓" : root.backend.taskState === "error" ? "Action failed" : "Task cancelled"); color: root.backend.taskState === "error" ? Colours.palette.m3error : Colours.palette.m3onSurface; elide: Text.ElideRight; Layout.maximumWidth: 330 }
            TextButton { id: cancelTask; visible: root.backend.busy && root.backend.operationCancellable; text: "Stop task"; type: TextButton.Text; onClicked: root.backend.cancelCurrent() }
        }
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
        anchors.rightMargin: root.inputPageActive
            ? sensitivityDockRect.implicitWidth + Tokens.padding.extraLarge
            : Tokens.padding.extraLarge
        nState: nState
        backend: root.backend
    }

    SensitivityDock {
        id: sensitivityDock

        anchors.centerIn: sensitivityDockRect
        backend: root.backend
        visible: root.inputPageActive
    }

    IconButton {
        id: addHotkeyButton
        anchors.centerIn: addHotkeyDockRect
        icon: "add"
        type: IconButton.Tonal
        visible: root.inputRootPageActive
        enabled: root.inputRootPageActive && !root.backend.busy
        activeFocusOnTab: true
        focus: root.inputRootPageActive
        Accessible.role: Accessible.Button
        Accessible.name: "Add hotkey"
        Accessible.description: "Create a new saved text shortcut"
        ToolTip.visible: hovered
        ToolTip.text: "Add hotkey"
        label.fill: pressed ? 1 : 0
        onClicked: root.createHotkey()
        Keys.onSpacePressed: event => { root.createHotkey(); event.accepted = true; }
        Keys.onReturnPressed: event => { root.createHotkey(); event.accepted = true; }
    }

    BlobRect {
        id: powerModeDock
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        group: blobGroup
        visible: root.powerPageActive
        opacity: root.powerPageActive ? root.blobColour.a : 0
        radius: Tokens.rounding.large
        implicitWidth: root.powerPageActive ? powerModeColumn.implicitWidth + Tokens.padding.large * 2 : 0
        implicitHeight: root.powerPageActive ? powerModeColumn.implicitHeight + Tokens.padding.large * 2 : 0

        ColumnLayout {
            id: powerModeColumn
            anchors.fill: parent
            anchors.margins: Tokens.padding.large
            visible: root.powerPageActive
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: [
                    { label: "Safe 80%", icon: "battery_5_bar", action: "safe" },
                    { label: "Full 100%", icon: "battery_full", action: "full" },
                    { label: "Auto 100 → 80", icon: "battery_charging_full", action: "auto" }
                ]

                delegate: IconTextButton {
                    required property var modelData
                    Layout.fillWidth: true
                    text: modelData.label
                    icon: modelData.icon
                    type: IconTextButton.Tonal
                    checked: (modelData.action === "safe" && root.powerData.full_mode !== true && root.powerData.auto_mode !== true && Number(root.powerData.end_threshold ?? 80) === 80)
                        || (modelData.action === "full" && root.powerData.full_mode === true)
                        || (modelData.action === "auto" && root.powerData.auto_mode === true)
                    enabled: !root.backend.busy
                    onClicked: root.runPowerMode(modelData.action)
                }
            }
        }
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
            if (root.backend.operationCancellable || root.backend.authVisible || root.backend.confirmationVisible)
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

    function createHotkey(): void {
        root.backend.setFormValue("hotkeys", "id", "");
        root.backend.setFormValue("hotkeys", "key", "");
        root.backend.setFormValue("hotkeys", "text", "");
        root.nState.openSubPage(1);
    }

    function runPowerMode(action: string): void {
        if (action === "safe")
            root.backend.requestConfirmation("battery", "safe", {}, true, "Restore 80% protection", "The saved safe charging thresholds will be restored.", "Battery threshold files.", "You can return to 100% mode from this page.");
        else if (action === "full")
            root.backend.requestConfirmation("battery", "full", {}, true, "Change battery limit", "The charging thresholds will change to 95–100%.", "Battery threshold files and the current charge policy.", "The saved safe limit remains available through 80% protection.");
        else if (action === "auto")
            root.backend.requestConfirmation("battery", "auto", {}, true, "Enable automatic battery protection", "The battery will allow 100% charging, then return to 80% protection.", "Battery thresholds and the auto-switch setting.", "Disable auto mode or restore the saved safe limit.");
    }

}
