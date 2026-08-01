pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.modules.nexus.common
import qs.modules.yesko.components
import qs.modules.yesko.design
import qs.modules.yesko.visuals

PageBase {
    id: root
    required property var backend
    title: "Power"

    property string requestedMode: ""
    property bool pendingVerification: false
    property int pendingBaselineRequestId: 0
    property string verificationError: ""
    property bool advancedExpanded: false
    property bool successVisible: false

    readonly property var battery: backend.moduleData("battery")
    readonly property bool batteryKnown: backend.statusCache.battery !== undefined || backend.snapshotData.modules?.battery !== undefined
    readonly property bool batteryFailed: batteryKnown && (battery.ok === false || battery.health === "fail")
    readonly property real capacity: battery.capacity === null || battery.capacity === undefined ? -1 : Number(battery.capacity)
    readonly property string chargingState: String(battery.charging_state ?? "unknown")
    readonly property int startThreshold: battery.start_threshold === null || battery.start_threshold === undefined ? -1 : Number(battery.start_threshold)
    readonly property int endThreshold: battery.end_threshold === null || battery.end_threshold === undefined ? -1 : Number(battery.end_threshold)
    readonly property string actualMode: {
        if (!batteryKnown || batteryFailed)
            return "unknown";
        const normalized = String(battery.mode ?? "");
        if (["safe", "auto", "full"].includes(normalized))
            return normalized;
        if (battery.auto_mode === true)
            return "auto";
        if (battery.full_mode === true)
            return "full";
        if (endThreshold >= 0 && endThreshold <= 85)
            return "safe";
        return "unknown";
    }
    readonly property bool compact: width < DesignMetrics.compactContentWidth
    readonly property bool powerBusy: backend.busy && backend.operationOwnerPage === "power"
    readonly property var latestPowerOperation: backend.operationHistory.find(operation => operation.ownerPage === "power") ?? ({})
    readonly property string selectedExplanation: actualMode === "safe"
        ? "Protects battery health by stopping near 80%."
        : actualMode === "full"
            ? "Allows a full charge when maximum runtime matters."
            : actualMode === "auto"
                ? "Charges to 100%, then returns to the safe 80% policy."
                : "Choose a mode after battery status is available."
    readonly property string summaryText: {
        const charge = capacity >= 0 ? Math.round(capacity) + "%" : "—%";
        const state = chargingState.length ? chargingState : "Unknown";
        const modeText = actualMode === "safe" ? "Safe 80%" : actualMode === "full" ? "Full 100%" : actualMode === "auto" ? "Auto 100 → 80" : "Mode unknown";
        return charge + " · " + state + " · " + modeText;
    }
    readonly property string updatedText: {
        const raw = backend.statusCache.battery?.updatedAt ?? battery.updated_at ?? "";
        if (!String(raw).length)
            return "Not checked yet";
        const date = new Date(raw);
        return isNaN(date.getTime()) ? String(raw) : date.toLocaleTimeString();
    }

    function confirmationFor(modeId: string): var {
        if (modeId === "safe")
            return {
                action: "safe",
                title: "Restore 80% protection",
                detail: "The saved safe charging thresholds will be restored.",
                impact: "Battery charging stops near the saved safe limit.",
                rollback: "You can switch to Full 100% or Auto mode later."
            };
        if (modeId === "full")
            return {
                action: "full",
                title: "Allow a full charge",
                detail: "The battery charging limit will change to 100% mode.",
                impact: "The charging thresholds will allow a full charge.",
                rollback: "Safe 80% remains available on this page."
            };
        return {
            action: "auto",
            title: "Enable Auto 100 → 80",
            detail: "The battery may charge to 100%, then YESKO returns it to the safe 80% policy.",
            impact: "Battery thresholds and the automatic switch setting change.",
            rollback: "Choose Safe 80% or Full 100% to leave Auto mode."
        };
    }

    function requestMode(modeId: string): void {
        if (backend.busy || !batteryKnown || batteryFailed || modeId === actualMode)
            return;
        const confirmation = confirmationFor(modeId);
        requestedMode = modeId;
        pendingVerification = false;
        verificationError = "";
        pendingBaselineRequestId = Number(backend.statusCache.battery?.requestId ?? 0);
        backend.requestConfirmation(
            "battery", confirmation.action, {}, true,
            confirmation.title, confirmation.detail, confirmation.impact, confirmation.rollback,
            false, "power"
        );
    }

    function verifyPendingMode(): void {
        if (!pendingVerification || !requestedMode.length)
            return;
        const cache = backend.statusCache.battery;
        if (!cache || Number(cache.requestId ?? 0) <= pendingBaselineRequestId)
            return;
        pendingVerification = false;
        if (actualMode === requestedMode) {
            requestedMode = "";
            verificationError = "";
            successVisible = true;
            successTimer.restart();
        } else {
            requestedMode = "";
            verificationError = "The battery command completed, but the refreshed status did not confirm the new mode. The previous visual state was restored."
        }
    }

    function consumeRequestedFocus(): void {
        if (!visible || backend.requestedFocusPage !== "power")
            return;
        const target = backend.requestedFocusControl === "safe-80" ? "safe" : actualMode === "unknown" ? "safe" : actualMode;
        batteryVisual.focusMode(target);
        backend.clearPageFocus("power", backend.requestedFocusControl);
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
                Layout.minimumHeight: 440
                Layout.preferredHeight: DesignMetrics.responsiveValue(440, 540, 620, root.width, root.height)
                active: root.powerBusy
                warning: root.actualMode === "full"
                error: root.batteryFailed || root.verificationError.length > 0

                LoadingSkeleton { anchors.fill: parent; visible: !root.batteryKnown }
                InlineMessage {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.batteryFailed
                    severity: "error"
                    title: "Battery status is unavailable"
                    message: root.battery.humanSummary ?? root.battery.error ?? "YESKO could not read the current battery state."
                    actionText: "Try again"
                    onActionTriggered: root.backend.refreshStatus("battery")
                }
                BatteryHero {
                    id: batteryVisual
                    anchors.centerIn: parent
                    width: Math.min(parent.width, DesignMetrics.responsiveValue(500, 620, 720, root.width, root.height))
                    height: Math.min(parent.height, DesignMetrics.responsiveValue(440, 540, 620, root.width, root.height))
                    visible: root.batteryKnown && !root.batteryFailed
                    capacity: root.capacity
                    chargingState: root.chargingState
                    startThreshold: root.startThreshold
                    endThreshold: root.endThreshold
                    mode: root.actualMode
                    pendingMode: root.requestedMode
                    busy: root.powerBusy || root.pendingVerification
                    error: root.verificationError.length > 0 || (root.latestPowerOperation.state === "error" && !root.powerBusy)
                    pageActive: root.visible
                    reducedMotion: MotionTokens.reducedMotion
                    onModePreviewRequested: modeId => root.requestMode(modeId)
                }
                StatusBadge {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    status: "success"
                    icon: "check"
                    text: "Mode confirmed"
                    visible: root.successVisible
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 5
                Layout.minimumHeight: 440
                Layout.preferredHeight: DesignMetrics.responsiveValue(440, 540, 620, root.width, root.height)
                active: root.powerBusy
                error: root.verificationError.length > 0

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space16

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space12
                        MaterialIcon { text: batteryVisual.charging ? "battery_charging_full" : "battery_5_bar"; color: ThemeRoles.accent; fontStyle: Tokens.font.icon.large }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: DesignMetrics.space2
                            Text { text: root.capacity >= 0 ? Math.round(root.capacity) + "%" : "—%"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.heroTextPreferred; font.weight: Font.Bold }
                            Text { Layout.fillWidth: true; text: root.summaryText; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.secondaryText; elide: Text.ElideRight }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        implicitHeight: statusGrid.implicitHeight + DesignMetrics.space24
                        radius: DesignMetrics.radiusSmallCard
                        color: ThemeRoles.surface
                        border.width: 1
                        border.color: ThemeRoles.cardBorder
                        GridLayout {
                            id: statusGrid
                            anchors.fill: parent
                            anchors.margins: DesignMetrics.space12
                            columns: 2
                            columnSpacing: DesignMetrics.space16
                            rowSpacing: DesignMetrics.space12
                            Text { text: "State"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                            Text { Layout.fillWidth: true; text: root.chargingState; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; horizontalAlignment: Text.AlignRight; elide: Text.ElideRight }
                            Text { text: "Threshold"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                            Text { Layout.fillWidth: true; text: root.startThreshold >= 0 && root.endThreshold >= 0 ? root.startThreshold + "–" + root.endThreshold + "%" : "Unknown"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; horizontalAlignment: Text.AlignRight }
                            Text { text: "Mode"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                            Text { Layout.fillWidth: true; text: root.actualMode === "safe" ? "Safe 80%" : root.actualMode === "full" ? "Full 100%" : root.actualMode === "auto" ? "Auto 100 → 80" : "Unknown"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; horizontalAlignment: Text.AlignRight }
                            Text { text: "Refreshed"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.labelText }
                            Text { Layout.fillWidth: true; text: root.updatedText; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; horizontalAlignment: Text.AlignRight }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space4
                        Text { text: "Selected mode"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
                        Text { Layout.fillWidth: true; text: root.selectedExplanation; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap; maximumLineCount: 2; elide: Text.ElideRight }
                    }

                    InlineMessage {
                        Layout.fillWidth: true
                        visible: root.requestedMode.length > 0 && !root.verificationError.length
                        severity: root.pendingVerification ? "information" : "warning"
                        title: root.pendingVerification ? "Verifying battery mode" : "Mode preview"
                        message: root.pendingVerification ? "YESKO is refreshing the battery state before confirming the visual change." : "Confirm the change to apply this preview."
                    }
                    InlineMessage {
                        Layout.fillWidth: true
                        visible: root.verificationError.length > 0
                        severity: "error"
                        title: "Battery mode was not confirmed"
                        message: root.verificationError
                        actionText: "Refresh"
                        onActionTriggered: root.backend.refreshStatus("battery")
                    }
                    InlineMessage {
                        Layout.fillWidth: true
                        visible: !root.powerBusy && root.latestPowerOperation.ownerPage === "power" && root.latestPowerOperation.state === "error" && !root.verificationError.length
                        severity: "error"
                        title: "Battery setting failed"
                        message: root.latestPowerOperation.summary ?? "The previous charging mode remains active."
                    }

                    Item { Layout.fillHeight: true }

                    AdvancedDrawer {
                        Layout.fillWidth: true
                        title: "Advanced battery automation"
                        expanded: root.advancedExpanded
                        onToggled: expanded => root.advancedExpanded = expanded
                        Text { width: parent.width; text: "Install the timer used by Auto 100 → 80 mode."; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.secondaryText; wrapMode: Text.Wrap }
                        VisualActionButton {
                            width: parent.width
                            text: root.powerBusy && root.backend.operationAction === "install_timer" ? "Installing timer…" : "Install auto-switch timer"
                            icon: "timer"
                            kind: "tonal"
                            loading: root.powerBusy && root.backend.operationAction === "install_timer"
                            enabled: !root.backend.busy
                            onClicked: root.backend.requestConfirmation(
                                "battery", "install_timer", {}, true,
                                "Install battery timer",
                                "A timer will monitor the battery and return it to protection after a full charge.",
                                "Systemd timer and service files are installed.",
                                "The timer can be disabled or removed from the battery project.",
                                false, "power"
                            )
                        }
                    }
                }
            }
        }

        Timer { id: successTimer; interval: MotionTokens.successHold; repeat: false; onTriggered: root.successVisible = false }

        Connections {
        target: backend
        function onOperationFinished(): void {
            const completed = backend.operationHistory[0] ?? ({});
            if (completed.ownerPage !== "power")
                return;
            if (!["safe", "full", "auto"].includes(completed.action))
                return;
            if (completed.state === "success") {
                root.pendingVerification = true;
            } else {
                root.pendingVerification = false;
                root.requestedMode = "";
                if (completed.state === "error")
                    root.verificationError = completed.summary ?? "The battery setting failed. The previous mode remains active.";
            }
        }
        function onChanged(): void {
            root.verifyPendingMode();
            Qt.callLater(root.consumeRequestedFocus);
        }
        function onRequestedFocusControlChanged(): void { Qt.callLater(root.consumeRequestedFocus); }
        }
    }

    Component.onCompleted: {
        backend.refreshStatus("battery");
        Qt.callLater(root.consumeRequestedFocus);
    }
    onVisibleChanged: if (visible) Qt.callLater(root.consumeRequestedFocus)
}
