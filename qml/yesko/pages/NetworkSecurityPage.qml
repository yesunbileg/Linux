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
    title: "Network & Security"

    property bool dnsActionsOpen: false
    property string pendingDnsAction: ""
    property var expectedManaged: null
    property string pendingSudoPolicy: ""
    property int pendingBaselineRequestId: 0
    property bool pendingVerification: false
    property string verificationError: ""
    property bool successVisible: false

    readonly property var network: backend.moduleData("network")
    readonly property var dns: network.dns ?? ({})
    readonly property var sudo: network.sudo ?? ({})
    readonly property bool networkKnown: backend.statusCache.network !== undefined || backend.snapshotData.modules?.network !== undefined
    readonly property bool networkFailed: networkKnown && (network.ok === false && dns.ok === false && sudo.ok === false)
    readonly property bool compact: width < DesignMetrics.compactContentWidth
    readonly property bool networkBusy: backend.busy && backend.operationOwnerPage === "network"
    readonly property var latestNetworkOperation: backend.operationHistory.find(operation => operation.ownerPage === "network") ?? ({})
    readonly property string dnsLabel: dns.managed === true ? "Managed DNS" : dns.managed === false ? "Standard DNS" : "DNS unknown"
    readonly property string sudoPolicyId: sudo.policy_default === true ? "default"
                                                    : Number(sudo.policy_minutes) === 5 ? "5"
                                                    : Number(sudo.policy_minutes) === 15 ? "15"
                                                    : Number(sudo.policy_minutes) === 30 ? "30"
                                                    : "unknown"
    readonly property string sudoPolicyLabel: sudoPolicyId === "default" ? "Default"
                                                       : sudoPolicyId === "unknown" ? "Unknown"
                                                       : sudoPolicyId + " min"

    function requestDnsAction(actionName: string): void {
        dnsActionsOpen = false;
        verificationError = "";
        if (actionName === "dns_check") {
            backend.runAction("network", "dns_check", {}, "network");
            return;
        }
        pendingDnsAction = actionName;
        pendingSudoPolicy = "";
        pendingVerification = false;
        pendingBaselineRequestId = Number(backend.statusCache.network?.requestId ?? 0);
        const current = dnsLabel;
        if (actionName === "dns_on") {
            expectedManaged = true;
            backend.requestConfirmation(
                "network", "dns_on", {}, true,
                "Enable managed DNS",
                current + " → Managed DNS",
                "The managed resolver policy and DNS service will be enabled.",
                "The previous DNS configuration is saved and can be restored.",
                false, "network"
            );
        } else if (actionName === "dns_off") {
            expectedManaged = false;
            backend.requestConfirmation(
                "network", "dns_off", {}, true,
                "Disable managed DNS",
                current + " → Standard DNS",
                "The managed resolver policy will be disabled.",
                "The managed configuration remains available for later use.",
                false, "network"
            );
        } else {
            expectedManaged = null;
            backend.requestConfirmation(
                "network", "dns_rollback", {}, true,
                "Restore previous DNS",
                current + " → Previous saved DNS",
                "The last saved resolver configuration will be restored.",
                "The current resolver state is preserved according to the DNS tool's rollback behavior.",
                false, "network"
            );
        }
    }

    function requestSudoPolicy(policyId: string): void {
        if (backend.busy || policyId === sudoPolicyId)
            return;
        pendingSudoPolicy = policyId;
        pendingDnsAction = "";
        pendingVerification = false;
        verificationError = "";
        pendingBaselineRequestId = Number(backend.statusCache.network?.requestId ?? 0);
        const action = policyId === "default" ? "sudo_reset" : "sudo_" + policyId;
        const target = policyId === "default" ? "Default" : policyId + " min";
        backend.requestConfirmation(
            "network", action, {}, true,
            "Change sudo timeout",
            sudoPolicyLabel + " → " + target,
            "The YESKO administrator-session timeout policy will change.",
            "Choose another timeout or Default to change it again.",
            false, "network"
        );
    }

    function verifyPendingMutation(): void {
        if (!pendingVerification)
            return;
        const cache = backend.statusCache.network;
        if (!cache || Number(cache.requestId ?? 0) <= pendingBaselineRequestId)
            return;
        pendingVerification = false;
        let confirmed = true;
        if (pendingDnsAction === "dns_on" || pendingDnsAction === "dns_off")
            confirmed = dns.managed === expectedManaged;
        else if (pendingSudoPolicy.length)
            confirmed = sudoPolicyId === pendingSudoPolicy;
        if (confirmed) {
            successVisible = true;
            successTimer.restart();
            pendingDnsAction = "";
            pendingSudoPolicy = "";
            expectedManaged = null;
            verificationError = "";
        } else {
            pendingDnsAction = "";
            pendingSudoPolicy = "";
            expectedManaged = null;
            verificationError = "The command completed, but the refreshed network status did not confirm the requested setting. The current visual state was kept."
        }
    }

    function consumeRequestedFocus(): void {
        if (!visible || backend.requestedFocusPage !== "network")
            return;
        if (backend.requestedFocusControl === "dns-test")
            testDnsButton.forceActiveFocus();
        else
            shieldVisual.focusShield();
        backend.clearPageFocus("network", backend.requestedFocusControl);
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
                Layout.minimumHeight: 360
                Layout.preferredHeight: DesignMetrics.responsiveValue(360, 400, 440, root.width, root.height)
                active: root.networkBusy && String(root.backend.operationAction).startsWith("dns")
                warning: root.dns.managed === true && root.dns.healthy === false
                error: root.dns.ok === false || root.verificationError.length > 0

                LoadingSkeleton { anchors.fill: parent; visible: !root.networkKnown }
                NetworkShield {
                    id: shieldVisual
                    anchors.centerIn: parent
                    width: Math.min(parent.width, DesignMetrics.responsiveValue(500, 620, 720, root.width, root.height))
                    height: Math.min(parent.height, DesignMetrics.responsiveValue(310, 360, 420, root.width, root.height))
                    visible: root.networkKnown
                    managed: root.dns.managed
                    healthy: root.dns.healthy
                    provider: String(root.dns.provider ?? "")
                    backendError: root.dns.ok === false
                    busy: root.networkBusy && String(root.backend.operationAction).startsWith("dns")
                    pageActive: root.visible
                    reducedMotion: MotionTokens.reducedMotion
                    onShieldActivated: root.dnsActionsOpen = !root.dnsActionsOpen
                }

                GlassPanel {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    width: 250
                    implicitHeight: dnsActionColumn.implicitHeight + DesignMetrics.space32
                    height: implicitHeight
                    visible: root.dnsActionsOpen
                    depthLevel: 3
                    contentPadding: DesignMetrics.space16
                    ColumnLayout {
                        id: dnsActionColumn
                        anchors.fill: parent
                        spacing: DesignMetrics.space8
                        Text { Layout.fillWidth: true; text: root.dns.summary ?? root.dnsLabel; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold; wrapMode: Text.Wrap }
                        VisualActionButton { Layout.fillWidth: true; text: "Test DNS"; icon: "fact_check"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.requestDnsAction("dns_check") }
                        VisualActionButton { Layout.fillWidth: true; visible: root.dns.managed === false; text: "Enable managed DNS"; icon: "shield"; kind: "primary"; enabled: !root.backend.busy; onClicked: root.requestDnsAction("dns_on") }
                        VisualActionButton { Layout.fillWidth: true; visible: root.dns.managed === true; text: "Disable managed DNS"; icon: "shield_open"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.requestDnsAction("dns_off") }
                        VisualActionButton { Layout.fillWidth: true; visible: root.dns.managed === true && root.dns.rollback_available === true; text: "Restore previous DNS"; icon: "undo"; kind: "danger"; enabled: !root.backend.busy; onClicked: root.requestDnsAction("dns_rollback") }
                        VisualActionButton { Layout.fillWidth: true; text: "Close"; icon: "close"; kind: "text"; onClicked: root.dnsActionsOpen = false }
                    }
                }

                StatusBadge { anchors.right: parent.right; anchors.bottom: parent.bottom; visible: root.successVisible; status: "success"; icon: "check"; text: "Setting confirmed" }
            }

            HeroStage {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 5
                Layout.minimumHeight: 360
                Layout.preferredHeight: DesignMetrics.responsiveValue(360, 400, 440, root.width, root.height)
                active: root.networkBusy && String(root.backend.operationAction).startsWith("sudo")
                error: root.sudo.ok === false

                LoadingSkeleton { anchors.fill: parent; visible: !root.networkKnown }
                SudoClock {
                    id: sudoClock
                    anchors.fill: parent
                    anchors.margins: DesignMetrics.space8
                    visible: root.networkKnown
                    policyMinutes: root.sudo.policy_minutes === null || root.sudo.policy_minutes === undefined ? -1 : Number(root.sudo.policy_minutes)
                    policyDefault: root.sudo.policy_default === true
                    cacheActive: root.sudo.cache_active
                    remainingMinutes: root.sudo.remaining_minutes === null || root.sudo.remaining_minutes === undefined ? -1 : Number(root.sudo.remaining_minutes)
                    remainingReliable: root.sudo.remaining_reliable === true
                    pendingPolicy: root.pendingSudoPolicy
                    busy: root.networkBusy && String(root.backend.operationAction).startsWith("sudo")
                    error: root.sudo.ok === false
                    reducedMotion: MotionTokens.reducedMotion
                    onPolicyRequested: policyId => root.requestSudoPolicy(policyId)
                    onLockRequested: root.backend.runAction("network", "sudo_lock", {}, "network")
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 7
                Layout.minimumHeight: 190
                error: root.dns.ok === false || root.verificationError.length > 0

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "DNS"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                        StatusBadge { status: root.dns.ok === false ? "error" : root.dns.healthy === false ? "warning" : root.dns.managed === true && root.dns.healthy === true ? "success" : "neutral"; text: root.dns.summary ?? root.dnsLabel }
                    }
                    Text { Layout.fillWidth: true; text: root.dns.provider ? "Resolver: " + root.dns.provider : "Resolver details are not reported by the DNS tool."; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: DesignMetrics.space12
                        VisualActionButton { id: testDnsButton; text: root.networkBusy && root.backend.operationAction === "dns_check" ? "Testing…" : "Test DNS"; icon: "fact_check"; kind: "primary"; loading: root.networkBusy && root.backend.operationAction === "dns_check"; enabled: !root.backend.busy; onClicked: root.requestDnsAction("dns_check") }
                        VisualActionButton { text: "DNS actions"; icon: "tune"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.dnsActionsOpen = true }
                    }
                    InlineMessage { Layout.fillWidth: true; visible: root.dns.ok === false; severity: "error"; title: "DNS status is unavailable"; message: root.dns.humanSummary ?? "YESKO could not read the DNS state."; actionText: "Try again"; onActionTriggered: root.backend.refreshStatus("network") }
                    InlineMessage { Layout.fillWidth: true; visible: root.verificationError.length > 0; severity: "error"; title: "Setting was not confirmed"; message: root.verificationError; actionText: "Refresh"; onActionTriggered: root.backend.refreshStatus("network") }
                }
            }

            GlassPanel {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 5
                Layout.minimumHeight: 190
                error: root.sudo.ok === false

                ColumnLayout {
                    anchors.fill: parent
                    spacing: DesignMetrics.space12
                    RowLayout {
                        Layout.fillWidth: true
                        Text { Layout.fillWidth: true; text: "Administrator access"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.cardTitleText; font.weight: Font.DemiBold }
                        StatusBadge { status: root.sudo.ok === false ? "error" : root.sudo.cache_active === true ? "active" : "neutral"; text: root.sudoPolicyLabel }
                    }
                    Text { Layout.fillWidth: true; text: root.sudo.cache_active === true ? "A sudo authentication cache is active." : root.sudo.cache_active === false ? "No active sudo cache is reported." : "The sudo tool did not report whether a cache is active."; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }
                    InlineMessage { Layout.fillWidth: true; visible: root.sudo.ok === false; severity: "error"; title: "Sudo status is unavailable"; message: root.sudo.humanSummary ?? "YESKO could not read the sudo policy."; actionText: "Try again"; onActionTriggered: root.backend.refreshStatus("network") }
                    InlineMessage { Layout.fillWidth: true; visible: !root.networkBusy && root.latestNetworkOperation.ownerPage === "network" && root.latestNetworkOperation.state === "error" && !root.verificationError.length; severity: "error"; title: "Security action failed"; message: root.latestNetworkOperation.summary ?? "The previous setting remains active." }
                }
            }
        }

        Timer { id: successTimer; interval: MotionTokens.successHold; repeat: false; onTriggered: root.successVisible = false }

        Connections {
            target: backend
            function onOperationFinished(): void {
                const completed = backend.operationHistory[0] ?? ({});
                if (completed.ownerPage !== "network")
                    return;
                const mutation = ["dns_on", "dns_off", "dns_rollback", "sudo_5", "sudo_15", "sudo_30", "sudo_reset"].includes(completed.action);
                if (!mutation)
                    return;
                if (completed.state === "success") {
                    root.pendingVerification = true;
                } else {
                    root.pendingVerification = false;
                    root.pendingDnsAction = "";
                    root.pendingSudoPolicy = "";
                    root.expectedManaged = null;
                    if (completed.state === "error")
                        root.verificationError = completed.summary ?? "The security action failed. The previous setting remains active.";
                }
            }
            function onChanged(): void {
                root.verifyPendingMutation();
                Qt.callLater(root.consumeRequestedFocus);
            }
            function onRequestedFocusControlChanged(): void { Qt.callLater(root.consumeRequestedFocus); }
        }
    }

    Component.onCompleted: {
        backend.refreshStatus("network");
        Qt.callLater(root.consumeRequestedFocus);
    }
    onVisibleChanged: {
        if (!visible)
            dnsActionsOpen = false;
        else
            Qt.callLater(root.consumeRequestedFocus);
    }
}
