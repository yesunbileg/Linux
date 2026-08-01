import QtQuick
import QtQuick.Layouts
import Caelestia.Blobs
import Caelestia.Config
import qs.components
import qs.services
import qs.modules.nexus as NexusModule
import qs.modules.yesko.components
import qs.modules.yesko.design

Item {
    id: root

    required property var backend
    property bool closeConfirmVisible: false
    property bool commandPaletteOpen: false
    property bool taskDrawerOpen: false
    property bool taskResultDismissed: true

    readonly property NexusModule.NexusState nState: NexusModule.NexusState {
        id: nState
        onClose: root.requestClose()
    }
    property color blobColour: ThemeRoles.surfaceLow
    signal close

    readonly property var currentPage: PageRegistry.pages[nState.currentPageIdx] ?? PageRegistry.pages[0]
    readonly property var lastOperation: backend.operationHistory.length ? backend.operationHistory[0] : ({})
    readonly property var displayOperation: backend.busy ? backend.activeOperation : lastOperation
    readonly property bool showTaskPill: backend.busy || (!taskResultDismissed && ["success", "warning", "error", "cancelled"].includes(displayOperation?.state))
    readonly property var commandEntries: {
        const entries = CommandRegistry.commands.slice();
        for (const operation of backend.operationHistory.slice(0, 5)) {
            const pageIndex = root.pageIndexForId(operation.ownerPage);
            entries.push({
                label: "Recent · " + (operation.label || operation.action || "Operation"),
                description: operation.summary || operation.state || "Recent operation",
                keywords: "recent history " + (operation.module || "") + " " + (operation.action || ""),
                icon: operation.state === "error" ? "error" : operation.state === "success" ? "check" : "history",
                page: operation.ownerPage,
                pageIndex: pageIndex,
                behavior: "navigate"
            });
        }
        return entries;
    }

    implicitHeight: DesignMetrics.clamp(nState.screen.height * Tokens.sizes.nexus.heightMult,
                                        DesignMetrics.minimumWindowHeight,
                                        DesignMetrics.maximumWindowHeight)
    implicitWidth: DesignMetrics.clamp(implicitHeight * Tokens.sizes.nexus.ratio,
                                       DesignMetrics.minimumWindowWidth,
                                       DesignMetrics.maximumWindowWidth)

    function syncMotionPreference(): void {
        MotionTokens.reducedMotion = backend.reducedMotion === true;
    }

    function pageIndexForId(pageId: string): int {
        for (let index = 0; index < PageRegistry.pages.length; ++index) {
            if (PageRegistry.pages[index].pageId === pageId)
                return index;
        }
        return 0;
    }

    function pageSummary(): string {
        if (backend.busy && backend.operationOwnerPage === currentPage.pageId)
            return backend.operationProgressReliable ? Math.round(backend.operationProgress) + "%"
                                                     : backend.operationStepCount > 0 ? "Step " + backend.operationStepIndex + " of " + backend.operationStepCount
                                                                                     : backend.taskStage || "Working";
        const data = backend.moduleData(currentPage.module);
        const state = String(data?.state ?? data?.health ?? "");
        return state.length ? state : currentPage.description;
    }

    function refreshCurrentPage(): void {
        if (currentPage.pageId === "home")
            backend.refreshSnapshot();
        else
            backend.refreshStatus(currentPage.module);
    }

    function openCommandPalette(): void {
        commandPaletteOpen = true;
    }

    function closeCommandPalette(): void {
        commandPaletteOpen = false;
        nav.focusPage(nState.currentPageIdx);
    }

    function handleCommand(command: var): void {
        commandPaletteOpen = false;
        if (!command)
            return;
        if (command.dangerous === true || command.behavior === "navigate") {
            nState.currentPageIdx = Math.max(0, Number(command.pageIndex ?? 0));
            return;
        }
        if (command.behavior === "action") {
            backend.runAction(command.module, command.action, {}, command.page ?? backend.ownerForModule(command.module));
            return;
        }
        if (command.behavior === "task")
            backend.runTask(command.module, command.action, {}, command.page ?? backend.ownerForModule(command.module));
    }

    function dismissTaskResult(): void {
        taskResultDismissed = true;
        taskDrawerOpen = false;
        taskSuccessTimer.stop();
    }

    function requestClose(): void {
        if (backend.busy)
            closeConfirmVisible = true;
        else
            WindowFactory.forceClose();
    }

    Shortcut { sequence: "Ctrl+K"; onActivated: root.openCommandPalette() }
    Shortcut { sequence: "Ctrl+R"; onActivated: root.refreshCurrentPage() }

    TapHandler { onTapped: root.focus = true }

    BlobGroup {
        id: blobGroup
        smoothing: Tokens.rounding.medium
        color: root.blobColour
    }

    BlobInvertedRect {
        anchors.fill: parent
        group: blobGroup
        opacity: root.blobColour.a
        radius: DesignMetrics.radiusMainPanel
        borderLeft: nav.width + shellMargin * 2
        borderRight: shellMargin
        borderTop: shellMargin
        borderBottom: shellMargin
    }

    readonly property int shellMargin: DesignMetrics.pageHorizontalPaddingFor(width)

    NavPane {
        id: nav
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.margins: root.shellMargin
        nState: root.nState
        backend: root.backend
        width: DesignMetrics.sidebarWidthFor(root.width, root.width - root.shellMargin * 2)
        z: 5
    }

    Item {
        id: mainRegion
        anchors.left: nav.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.shellMargin
        anchors.rightMargin: root.shellMargin
        anchors.topMargin: root.shellMargin
        anchors.bottomMargin: root.shellMargin

        Item {
            id: mainFrame
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, DesignMetrics.maximumContentWidth)

            GlassPanel {
                id: header
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                height: DesignMetrics.headerPreferredHeight
                panelRadius: DesignMetrics.radiusSmallCard
                contentPadding: DesignMetrics.space12
                depthLevel: 1

                RowLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space2
                        Text {
                            Layout.fillWidth: true
                            text: root.currentPage.label
                            color: ThemeRoles.textPrimary
                            font.pixelSize: DesignMetrics.cardTitleText
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            Accessible.role: Accessible.Heading
                            Accessible.name: text
                        }
                        Text {
                            Layout.fillWidth: true
                            text: root.pageSummary()
                            color: ThemeRoles.textSecondary
                            font.pixelSize: DesignMetrics.secondaryText
                            elide: Text.ElideRight
                            Accessible.role: Accessible.StaticText
                            Accessible.name: text
                        }
                    }

                    TaskPill {
                        visible: root.showTaskPill
                        operation: root.displayOperation
                        onClicked: root.taskDrawerOpen = true
                    }
                    VisualIconButton {
                        icon: "refresh"
                        label: "Refresh " + root.currentPage.label
                        loading: root.backend.busy && root.backend.operationKind === "snapshot"
                        onClicked: root.refreshCurrentPage()
                    }
                    VisualIconButton {
                        icon: "close"
                        label: "Close YESKO Control Center"
                        onClicked: root.requestClose()
                    }
                }
            }

            Pages {
                id: pages
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: header.bottom
                anchors.bottom: parent.bottom
                anchors.topMargin: DesignMetrics.space16
                nState: root.nState
                backend: root.backend
            }
        }
    }

    AuthDialog { backend: root.backend }

    CloseTaskDialog {
        backend: root.backend
        visible: root.closeConfirmVisible
        onContinueTask: {
            root.closeConfirmVisible = false;
            WindowFactory.hideForTask();
        }
        onCancelDialog: root.closeConfirmVisible = false
        onStopAndClose: {
            root.closeConfirmVisible = false;
            root.backend.cancelCurrent();
            WindowFactory.forceClose();
        }
    }

    ConfirmationDialog {
        backend: root.backend
        visible: root.backend.confirmationVisible
    }

    TaskDrawer {
        operation: root.displayOperation
        open: root.taskDrawerOpen
        onCloseRequested: root.taskDrawerOpen = false
        onCancelRequested: root.backend.cancelCurrent()
        onDismissRequested: root.dismissTaskResult()
    }

    CommandPalette {
        open: root.commandPaletteOpen
        commands: root.commandEntries
        onDismissed: root.closeCommandPalette()
        onCommandChosen: command => root.handleCommand(command)
    }

    Timer {
        id: taskSuccessTimer
        interval: MotionTokens.taskSuccessHold
        repeat: false
        onTriggered: {
            if (["success", "cancelled"].includes(root.lastOperation?.state))
                root.taskResultDismissed = true;
        }
    }

    Component.onCompleted: root.syncMotionPreference()

    Connections {
        target: root.backend
        function onChanged(): void {
            root.syncMotionPreference();
            if (root.backend.busy) {
                root.taskResultDismissed = false;
                taskSuccessTimer.stop();
            }
        }
        function onOperationFinished(): void {
            root.taskResultDismissed = false;
            if (["success", "cancelled"].includes(root.backend.operationHistory[0]?.state))
                taskSuccessTimer.restart();
        }
    }

    Behavior on blobColour { CAnim {} }
}
