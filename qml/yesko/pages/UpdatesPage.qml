pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.components
import qs.modules.nexus.common
import qs.modules.yesko.components
import qs.modules.yesko.design
import qs.modules.yesko.visuals

PageBase {
    id: root
    required property var backend
    title: "Maintenance"

    property string selectedSnapshotPath: ""
    property string selectedDiagnostic: "core"
    property bool advancedExpanded: false

    readonly property var data: backend.moduleData("updates")
    readonly property var healthData: backend.moduleData("health")
    readonly property var versions: data.versions ?? ({})
    readonly property var snapshots: data.snapshots ?? []
    readonly property bool compact: width < DesignMetrics.compactContentWidth
    readonly property bool maintenanceBusy: backend.busy && backend.operationOwnerPage === "maintenance"
    readonly property bool diagnosticsBusy: backend.busy && backend.operationModule === "health" && backend.operationAction === "full"
    readonly property var activeMaintenanceOperation: maintenanceBusy ? backend.activeOperation : ({})
    readonly property var runOperation: maintenanceBusy && backend.operationModule === "updates" && backend.operationAction === "run"
                                                ? backend.activeOperation
                                                : backend.operationHistory.find(operation => operation.module === "updates" && operation.action === "run") ?? ({})
    readonly property var diagnosticsOperation: diagnosticsBusy
                                                ? backend.activeOperation
                                                : backend.operationHistory.find(operation => operation.module === "health" && operation.action === "full") ?? ({})
    readonly property var diagnosticChecks: diagnosticsOperation?.detail?.checks ?? healthData.checks ?? ({})
    readonly property var selectedSnapshot: snapshots.find(snapshot => snapshot.path === selectedSnapshotPath) ?? ({})
    readonly property bool updateFailed: runOperation?.state === "error"
    readonly property bool updateCancelled: runOperation?.state === "cancelled"
    readonly property bool hasUpdateSnapshot: String(runOperation?.snapshot ?? "").length > 0
    readonly property list<var> diagnosticModules: [
        { id: "input", label: "Input", icon: "keyboard" },
        { id: "media", label: "Media", icon: "music_note" },
        { id: "power", label: "Power", icon: "battery_charging_full" },
        { id: "network", label: "Network", icon: "shield" },
        { id: "maintenance", label: "Integration", icon: "system_update" },
        { id: "tools", label: "Tools", icon: "build" },
        { id: "core", label: "Core", icon: "hub" }
    ]

    function latestOperation(moduleName: string, actionName: string): var {
        if (backend.busy && backend.operationModule === moduleName && backend.operationAction === actionName)
            return backend.activeOperation;
        return backend.operationHistory.find(operation => operation.module === moduleName && operation.action === actionName) ?? ({});
    }

    function snapshotDate(snapshot: var): string {
        const raw = String(snapshot?.created_at ?? "");
        if (raw.length) {
            const parsed = new Date(raw);
            if (!isNaN(parsed.getTime()))
                return parsed.toLocaleString();
        }
        return String(snapshot?.id ?? "Backup");
    }

    function shortSnapshotDate(snapshot: var): string {
        const raw = String(snapshot?.created_at ?? "");
        if (raw.length) {
            const parsed = new Date(raw);
            if (!isNaN(parsed.getTime()))
                return parsed.toLocaleDateString() + " " + parsed.toLocaleTimeString();
        }
        return String(snapshot?.id ?? "backup");
    }

    function sizeLabel(snapshot: var): string {
        if (snapshot?.size_reliable !== true || snapshot?.size_bytes === null || snapshot?.size_bytes === undefined)
            return "Size not recorded";
        const bytes = Number(snapshot.size_bytes);
        if (bytes < 1024) return Math.round(bytes) + " B";
        if (bytes < 1024 * 1024) return (bytes / 1024).toFixed(1) + " KB";
        if (bytes < 1024 * 1024 * 1024) return (bytes / (1024 * 1024)).toFixed(1) + " MB";
        return (bytes / (1024 * 1024 * 1024)).toFixed(2) + " GB";
    }

    function affectedSummary(snapshot: var): string {
        const paths = snapshot?.affected_paths ?? [];
        if (!paths.length)
            return "The snapshot metadata does not list affected paths.";
        const shown = paths.slice(0, 3).map(path => String(path).split("/").filter(Boolean).pop()).join(", ");
        return shown + (paths.length > 3 ? " and " + (paths.length - 3) + " more areas" : "");
    }

    function diagnosticState(moduleId: string): string {
        if (diagnosticsBusy)
            return "active";
        const value = String(diagnosticChecks?.[moduleId] ?? "not_checked");
        return value === "pass" ? "success"
             : value === "warning" ? "warning"
             : value === "fail" ? "error"
             : "neutral";
    }

    function diagnosticMessage(moduleId: string): string {
        if (diagnosticsBusy)
            return "Diagnostics are scanning the system. Per-module completion is not shown until the backend reports it.";
        const value = String(diagnosticChecks?.[moduleId] ?? "not_checked");
        return value === "pass" ? "This area passed the latest explicit diagnostic check."
             : value === "warning" ? "This area reported a warning and may need attention."
             : value === "fail" ? "This area failed the latest explicit diagnostic check."
             : "The diagnostic tool did not report a result for this area.";
    }

    function ensureSnapshotSelection(): void {
        if (selectedSnapshotPath.length && snapshots.some(snapshot => snapshot.path === selectedSnapshotPath))
            return;
        const complete = snapshots.find(snapshot => snapshot.complete === true);
        selectedSnapshotPath = complete?.path ?? snapshots[0]?.path ?? "";
    }

    function requestFullUpdate(): void {
        if (backend.busy)
            return;
        backend.requestConfirmation(
            "updates", "run", {}, true,
            "Update Caelestia safely",
            "YESKO will create a backup, check compatibility, update Caelestia, restore the YESKO integration, and verify the result.",
            "Caelestia packages, managed configuration, and the YESKO custom layer may change.",
            "The pre-update snapshot remains available for rollback.",
            true, "maintenance"
        );
    }

    function requestRollback(): void {
        if (backend.busy || !selectedSnapshot?.path || selectedSnapshot.complete !== true)
            return;
        const label = shortSnapshotDate(selectedSnapshot);
        backend.requestConfirmation(
            "updates", "rollback", { snapshot: selectedSnapshot.path }, false,
            "Restore " + label + " backup",
            "Current → " + label + ". YESKO will restore the files recorded by this complete snapshot.",
            affectedSummary(selectedSnapshot),
            "Before restoring, YESKO creates a new safety snapshot of the current state.",
            false, "maintenance"
        );
    }

    function consumeRequestedFocus(): void {
        if (!visible || backend.requestedFocusPage !== "maintenance")
            return;
        if (backend.requestedFocusControl === "update")
            updateButton.forceActiveFocus();
        else if (backend.requestedFocusControl === "diagnostics")
            diagnosticsButton.forceActiveFocus();
        backend.clearPageFocus("maintenance", backend.requestedFocusControl);
    }

    Flickable {
        id: pageScroll
        anchors.fill: parent
        contentWidth: width
        contentHeight: pageGrid.implicitHeight + DesignMetrics.pageBottomPaddingFor(root.width)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        GridLayout {
            id: pageGrid
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(root.cappedWidth, pageScroll.width)
            columns: root.compact ? 1 : 12
            columnSpacing: DesignMetrics.gridGapFor(root.width)
            rowSpacing: DesignMetrics.gridGapFor(root.width)

            HeroStage {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 7
                Layout.minimumHeight: 410
                Layout.preferredHeight: DesignMetrics.responsiveValue(410, 500, 580, root.width, root.height)
                active: root.maintenanceBusy
                warning: root.updateCancelled
                error: root.updateFailed

                MaintenanceStack {
                    anchors.centerIn: parent
                    width: Math.min(parent.width, DesignMetrics.responsiveValue(500, 620, 720, root.width, root.height))
                    height: Math.min(parent.height, DesignMetrics.responsiveValue(410, 500, 580, root.width, root.height))
                    operation: root.runOperation
                    pageActive: root.visible
                    reducedMotion: MotionTokens.reducedMotion
                }

                StatusBadge {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    visible: root.hasUpdateSnapshot && (root.updateFailed || root.runOperation?.state === "success")
                    status: root.updateFailed ? "warning" : "success"
                    icon: "backup"
                    text: root.updateFailed ? "Safety snapshot available" : "Backup retained"
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 5
                Layout.minimumHeight: 410
                Layout.preferredHeight: DesignMetrics.responsiveValue(410, 500, 580, root.width, root.height)
                active: root.maintenanceBusy
                error: root.updateFailed

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12

                    RowLayout {
                        Layout.fillWidth: true
                        Text {
                            Layout.fillWidth: true
                            text: "Safe maintenance"
                            color: ThemeRoles.textPrimary
                            font.pixelSize: DesignMetrics.cardTitleText
                            font.weight: Font.DemiBold
                        }
                        StatusBadge {
                            status: root.data.compatibility?.ok === true ? "success" : root.data.compatibility?.ok === false ? "error" : "neutral"
                            text: root.data.compatibility?.ok === true ? "Compatible" : root.data.compatibility?.ok === false ? "Needs attention" : "Not checked"
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Backup first, update second, then restore and verify the YESKO integration."
                        color: ThemeRoles.textSecondary
                        font.pixelSize: DesignMetrics.bodyText
                        wrapMode: Text.Wrap
                    }

                    VisualActionButton {
                        id: updateButton
                        Layout.preferredWidth: 210
                        Layout.preferredHeight: 48
                        Layout.alignment: Qt.AlignLeft
                        text: root.maintenanceBusy && root.backend.operationAction === "run" ? "Updating…" : "Update Caelestia safely"
                        icon: "system_update"
                        kind: "primary"
                        loading: root.maintenanceBusy && root.backend.operationAction === "run"
                        enabled: !root.backend.busy
                        accessibleDescription: "Create a snapshot, check compatibility, update Caelestia, restore YESKO, and verify"
                        onClicked: root.requestFullUpdate()
                    }

                    InlineMessage {
                        Layout.fillWidth: true
                        visible: root.updateFailed
                        severity: "error"
                        title: "Caelestia could not be updated"
                        message: "The update stopped at " + String(root.runOperation?.stage ?? "an unknown stage") + ". Your previous configuration remains available." + (root.hasUpdateSnapshot ? " A rollback snapshot was created." : "")
                        actionText: "Try again"
                        onActionTriggered: root.requestFullUpdate()
                    }
                    InlineMessage {
                        Layout.fillWidth: true
                        visible: root.updateCancelled
                        severity: "warning"
                        title: "Update cancelled"
                        message: "Completed stages remain recorded. The system was not marked as successfully updated."
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Recent backups"
                        color: ThemeRoles.textPrimary
                        font.pixelSize: DesignMetrics.sectionTitleText
                        font.weight: Font.DemiBold
                    }

                    EmptyState {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 130
                        visible: root.snapshots.length === 0
                        icon: "backup"
                        title: "No backups yet"
                        message: "Create a safe snapshot before changing the integration."
                        actionText: "Create backup"
                        onActionTriggered: root.backend.runUpdateOperation("backup")
                    }

                    Repeater {
                        model: root.snapshots
                        delegate: Rectangle {
                            id: snapshotCard
                            required property int index
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 76
                            radius: DesignMetrics.radiusSmallCard
                            color: root.selectedSnapshotPath === modelData.path ? ThemeRoles.accentContainer : ThemeRoles.surfaceContainer
                            border.width: activeFocus || root.selectedSnapshotPath === modelData.path ? 2 : 1
                            border.color: modelData.complete === true
                                          ? (root.selectedSnapshotPath === modelData.path ? ThemeRoles.accent : ThemeRoles.cardBorder)
                                          : ThemeRoles.error
                            activeFocusOnTab: true
                            opacity: enabled ? 1 : 0.58
                            enabled: modelData.complete === true

                            Accessible.role: Accessible.RadioButton
                            Accessible.name: "Backup " + root.snapshotDate(modelData)
                            Accessible.description: (modelData.complete === true ? "Complete. " : "Incomplete. ") + root.sizeLabel(modelData)
                            Accessible.checked: root.selectedSnapshotPath === modelData.path
                            Accessible.onPressAction: {
                                if (snapshotCard.enabled)
                                    root.selectedSnapshotPath = modelData.path;
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: DesignMetrics.space12
                                spacing: DesignMetrics.space12
                                Image {
                                    Layout.preferredWidth: 48
                                    Layout.preferredHeight: 40
                                    source: "../assets/svg/maintenance/maintenance_snapshot_card.svg"
                                    fillMode: Image.PreserveAspectFit
                                    opacity: snapshotCard.enabled ? 1 : 0.5
                                }
                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: DesignMetrics.space2
                                    Text { Layout.fillWidth: true; text: root.snapshotDate(snapshotCard.modelData); color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; font.weight: Font.DemiBold; elide: Text.ElideRight }
                                    Text { Layout.fillWidth: true; text: root.sizeLabel(snapshotCard.modelData); color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.secondaryText; elide: Text.ElideRight }
                                }
                                StatusBadge {
                                    status: snapshotCard.modelData.complete === true ? "success" : "error"
                                    text: snapshotCard.modelData.complete === true ? "Complete" : "Incomplete"
                                }
                            }

                            HoverHandler { id: snapshotHover; enabled: snapshotCard.enabled }
                            TapHandler { enabled: snapshotCard.enabled; onTapped: root.selectedSnapshotPath = snapshotCard.modelData.path }
                            Keys.onPressed: event => {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) && snapshotCard.enabled) {
                                    root.selectedSnapshotPath = snapshotCard.modelData.path;
                                    event.accepted = true;
                                }
                            }
                            y: snapshotHover.hovered ? -MotionTokens.translation(2) : 0
                            Behavior on y { NumberAnimation { duration: MotionTokens.duration(110); easing.type: MotionTokens.easingStandard } }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space8
                        VisualActionButton {
                            text: "Create backup"
                            icon: "backup"
                            kind: "tonal"
                            minimumButtonWidth: 128
                            enabled: !root.backend.busy
                            loading: root.maintenanceBusy && root.backend.operationAction === "backup"
                            onClicked: root.backend.runUpdateOperation("backup")
                        }
                        VisualActionButton {
                            text: root.selectedSnapshot?.path ? "Restore " + root.shortSnapshotDate(root.selectedSnapshot) : "Restore backup"
                            icon: "settings_backup_restore"
                            kind: "danger"
                            minimumButtonWidth: 146
                            enabled: !root.backend.busy && root.selectedSnapshot?.complete === true
                            loading: root.maintenanceBusy && root.backend.operationAction === "rollback"
                            onClicked: root.requestRollback()
                        }
                    }
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 12
                Layout.minimumHeight: 250
                active: root.diagnosticsBusy
                error: root.diagnosticsOperation?.state === "error"

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space16
                    RowLayout {
                        Layout.fillWidth: true
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: DesignMetrics.space2
                            Text { text: "System diagnostics"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                            Text { Layout.fillWidth: true; text: "Seven areas are shown only when the backend reports an explicit result."; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.secondaryText; wrapMode: Text.Wrap }
                        }
                        VisualActionButton {
                            id: diagnosticsButton
                            text: root.diagnosticsBusy ? "Scanning…" : "Run diagnostics"
                            icon: "health_and_safety"
                            kind: "tonal"
                            loading: root.diagnosticsBusy
                            enabled: !root.backend.busy
                            onClicked: root.backend.runTask("health", "full", {}, "maintenance")
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignHCenter
                        spacing: DesignMetrics.space20
                        Repeater {
                            id: diagnosticRepeater
                            model: root.diagnosticModules
                            delegate: ColumnLayout {
                                required property int index
                                required property var modelData
                                spacing: DesignMetrics.space4
                                StatusNode {
                                    Layout.alignment: Qt.AlignHCenter
                                    nodeSize: 52
                                    icon: parent.modelData.icon
                                    label: parent.modelData.label
                                    status: root.diagnosticState(parent.modelData.id)
                                    selected: root.selectedDiagnostic === parent.modelData.id
                                    pulsing: root.diagnosticsBusy
                                    onClicked: root.selectedDiagnostic = parent.modelData.id
                                }
                                Text {
                                    Layout.alignment: Qt.AlignHCenter
                                    text: parent.modelData.label
                                    color: ThemeRoles.textSecondary
                                    font.pixelSize: DesignMetrics.labelText
                                }
                            }
                        }
                    }

                    InlineMessage {
                        Layout.fillWidth: true
                        severity: root.diagnosticState(root.selectedDiagnostic) === "error" ? "error"
                                : root.diagnosticState(root.selectedDiagnostic) === "warning" ? "warning"
                                : root.diagnosticState(root.selectedDiagnostic) === "success" ? "success"
                                : "information"
                        title: root.diagnosticModules.find(item => item.id === root.selectedDiagnostic)?.label ?? "Diagnostics"
                        message: root.diagnosticMessage(root.selectedDiagnostic)
                        actionText: root.diagnosticsBusy ? "" : "Run again"
                        onActionTriggered: root.backend.runTask("health", "full", {}, "maintenance")
                    }
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 12
                Layout.minimumHeight: 120

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    AdvancedDrawer {
                        Layout.fillWidth: true
                        title: "Compatibility and technical options"
                        expanded: root.advancedExpanded
                        onToggled: expanded => root.advancedExpanded = expanded

                        RowLayout {
                            width: parent.width
                            spacing: DesignMetrics.space8
                            VisualActionButton { text: "Check compatibility"; icon: "fact_check"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runUpdateOperation("check") }
                            VisualActionButton { text: "Restore YESKO integration"; icon: "extension"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runUpdateOperation("reapply") }
                        }
                        Text { width: parent.width; text: "Caelestia Shell: " + (root.versions["caelestia-shell"] ?? "Unknown") + " · CLI: " + (root.versions["caelestia-cli"] ?? "Unknown") + " · Quickshell: " + (root.versions["quickshell-git"] ?? "Unknown"); color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.technicalText; wrapMode: Text.Wrap }
                        Text { width: parent.width; visible: root.selectedSnapshot?.path; text: "Selected snapshot path: " + String(root.selectedSnapshot?.path ?? ""); color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.technicalText; wrapMode: Text.WrapAnywhere }
                    }
                    OutputCard { Layout.fillWidth: true; backend: root.backend; moduleName: "updates"; ownerPage: "maintenance" }
                }
            }
        }

        Connections {
            target: backend
            function onChanged(): void {
                root.ensureSnapshotSelection();
                root.consumeRequestedFocus();
            }
            function onOperationFinished(): void {
                const completed = backend.operationHistory[0] ?? ({});
                if (completed.ownerPage !== "maintenance")
                    return;
                if (completed.module === "updates")
                    backend.refreshStatus("updates");
                if (completed.module === "health")
                    backend.refreshStatus("health");
            }
        }
    }

    onSnapshotsChanged: Qt.callLater(root.ensureSnapshotSelection)
    onVisibleChanged: if (visible) root.consumeRequestedFocus()

    Component.onCompleted: {
        backend.refreshStatus("updates");
        backend.refreshStatus("health");
        ensureSnapshotSelection();
        consumeRequestedFocus();
    }
}
