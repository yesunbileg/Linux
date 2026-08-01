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
    title: "Home"

    readonly property var overview: backend.snapshotData.overview ?? ({})
    readonly property var batteryData: backend.moduleData("battery")
    readonly property var networkData: backend.moduleData("network")
    readonly property bool compact: width < DesignMetrics.compactContentWidth

    function known(moduleName: string): bool {
        return backend.statusCache[moduleName] !== undefined
            || backend.snapshotData.modules?.[moduleName] !== undefined;
    }

    function rawStatus(moduleName: string): string {
        if (backend.busy && backend.operationOwnerPage === backend.ownerForModule(moduleName))
            return "active";
        if (!known(moduleName))
            return "neutral";
        const data = backend.moduleData(moduleName);
        const state = String(data?.health ?? data?.state ?? "").toLowerCase();
        if (["error", "fail", "failed"].includes(state) || data?.ok === false)
            return "error";
        if (["warning", "warn", "degraded"].includes(state))
            return "warning";
        return "success";
    }

    function combinedStatus(first: string, second: string): string {
        const values = [rawStatus(first), rawStatus(second)];
        if (values.includes("error")) return "error";
        if (values.includes("warning")) return "warning";
        if (values.includes("active")) return "active";
        if (values.every(value => value === "success")) return "success";
        return "neutral";
    }

    readonly property bool batteryNeedsAttention: known("battery")
        && batteryData.auto_mode !== true
        && Number(batteryData.end_threshold ?? 80) !== 80
    readonly property bool networkNeedsAttention: known("network")
        && (networkData.dns?.ok === false || networkData.dns?.healthy === false || ["error", "fail", "failed"].includes(String(networkData.health ?? networkData.state ?? "").toLowerCase()))

    readonly property var moduleVisuals: [
        { pageIndex: 1, pageId: "input", label: "Input", icon: "keyboard", angle: -150, status: combinedStatus("hotkeys", "touchpad") },
        { pageIndex: 2, pageId: "media", label: "Media", icon: "lyrics", angle: -90, status: rawStatus("media") },
        { pageIndex: 3, pageId: "power", label: "Power", icon: "battery_charging_full", angle: -30, status: batteryNeedsAttention ? "warning" : rawStatus("battery") },
        { pageIndex: 4, pageId: "network", label: "Network & Security", icon: "security", angle: 30, status: networkNeedsAttention ? "warning" : rawStatus("network") },
        { pageIndex: 5, pageId: "maintenance", label: "Maintenance", icon: "system_update", angle: 90, status: combinedStatus("updates", "health") },
        { pageIndex: 6, pageId: "tools", label: "Tools", icon: "construction", angle: 150, status: rawStatus("tools") }
    ]

    readonly property var attentionItems: {
        const items = [];
        if (batteryNeedsAttention)
            items.push({ title: "Battery protection is off", message: "Choose Safe 80% in Power.", icon: "battery_alert", pageIndex: 3, pageId: "power", controlId: "safe-80" });
        if (networkNeedsAttention)
            items.push({ title: "DNS needs attention", message: "Open Network & Security and test DNS.", icon: "dns", pageIndex: 4, pageId: "network", controlId: "dns-test" });
        for (const module of moduleVisuals) {
            if (module.status === "error" && !items.some(item => item.pageId === module.pageId))
                items.push({ title: module.label + " has an error", message: "Open the page to review the result.", icon: module.icon, pageIndex: module.pageIndex, pageId: module.pageId, controlId: "page-primary" });
        }
        return items;
    }
    readonly property int knownModuleCount: moduleVisuals.filter(module => module.status !== "neutral").length
    readonly property string overallState: moduleVisuals.some(module => module.status === "error") ? "error"
                                            : attentionItems.length > 0 ? "warning"
                                            : knownModuleCount === moduleVisuals.length ? "healthy"
                                            : "loading"

    function navigate(pageIndex: int, pageId: string, controlId = "page-primary"): void {
        backend.requestPageFocus(pageId, controlId);
        root.nState.currentPageIdx = pageIndex;
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: layout.implicitHeight + DesignMetrics.pageBottomPaddingFor(root.width)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        GridLayout {
            id: layout
            anchors.top: parent.top
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(root.cappedWidth, flick.width)
            columns: root.compact ? 1 : 12
            columnSpacing: DesignMetrics.gridGapFor(root.width)
            rowSpacing: DesignMetrics.gridGapFor(root.width)

            HeroStage {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 7
                Layout.preferredHeight: DesignMetrics.responsiveValue(410, 520, 600, root.width, root.height)
                Layout.minimumHeight: 410
                active: root.backend.busy

                CoreOrb {
                    anchors.fill: parent
                    modules: root.moduleVisuals
                    overallState: root.overallState
                    attentionCount: root.attentionItems.length
                    reducedMotion: MotionTokens.reducedMotion
                    onPageSelected: (pageIndex, pageId) => root.navigate(pageIndex, pageId)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.columnSpan: root.compact ? 1 : 5
                Layout.minimumWidth: root.compact ? 0 : 340
                Layout.maximumWidth: root.compact ? 16777215 : 400
                spacing: DesignMetrics.space16

                GlassPanel {
                    Layout.fillWidth: true
                    visible: root.backend.busy
                    implicitHeight: activeTaskContent.implicitHeight + DesignMetrics.space32
                    active: true
                    ColumnLayout {
                        id: activeTaskContent
                        anchors.fill: parent
                        spacing: DesignMetrics.space8
                        Text { Layout.fillWidth: true; text: "Active task"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
                        Text { Layout.fillWidth: true; text: root.backend.operationLabel; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText; wrapMode: Text.Wrap }
                        StatusBadge { status: "active"; text: root.backend.operationProgressReliable ? Math.round(root.backend.operationProgress) + "%" : root.backend.operationStepCount > 0 ? root.backend.operationStepIndex + "/" + root.backend.operationStepCount : root.backend.taskStage || "Working"; icon: "progress_activity" }
                    }
                }

                GlassPanel {
                    Layout.fillWidth: true
                    Layout.minimumHeight: 160
                    implicitHeight: Math.max(160, attentionColumn.implicitHeight + DesignMetrics.space32)
                    warning: root.attentionItems.length > 0

                    ColumnLayout {
                        id: attentionColumn
                        anchors.fill: parent
                        spacing: DesignMetrics.space8
                        Text { Layout.fillWidth: true; text: "Needs attention"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
                        EmptyState { Layout.fillWidth: true; visible: root.attentionItems.length === 0; icon: "check_circle"; title: "Nothing needs attention" }
                        Repeater {
                            model: root.attentionItems
                            delegate: VisualActionButton {
                                required property var modelData
                                Layout.fillWidth: true
                                minimumButtonHeight: 56
                                text: modelData.title
                                icon: modelData.icon
                                kind: "text"
                                warning: true
                                accessibleDescription: modelData.message
                                onClicked: root.navigate(modelData.pageIndex, modelData.pageId, modelData.controlId)
                            }
                        }
                    }
                }

                GlassPanel {
                    Layout.fillWidth: true
                    implicitHeight: quickColumn.implicitHeight + DesignMetrics.space32
                    ColumnLayout {
                        id: quickColumn
                        anchors.fill: parent
                        spacing: DesignMetrics.space12
                        Text { Layout.fillWidth: true; text: "Quick actions"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
                        GridLayout {
                            Layout.fillWidth: true
                            columns: 2
                            columnSpacing: DesignMetrics.space8
                            rowSpacing: DesignMetrics.space8
                            VisualActionButton { Layout.fillWidth: true; minimumButtonHeight: 72; text: "Safe 80%"; icon: "battery_5_bar"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.requestConfirmation("battery", "safe", {}, true, "Restore 80% protection", "The saved safe charging thresholds will be restored.", "Battery threshold files.", "You can return to full mode from Power.", false, "power") }
                            VisualActionButton { Layout.fillWidth: true; minimumButtonHeight: 72; text: "Lock sudo"; icon: "lock"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runAction("network", "sudo_lock", {}, "network") }
                            VisualActionButton { Layout.fillWidth: true; minimumButtonHeight: 72; text: "Show lyrics"; icon: "lyrics"; kind: "tonal"; enabled: !root.backend.busy; onClicked: root.backend.runAction("media", "show", {}, "media") }
                            VisualActionButton { Layout.fillWidth: true; minimumButtonHeight: 72; text: "New download"; icon: "download"; kind: "tonal"; onClicked: root.navigate(2, "media", "download-url") }
                        }
                    }
                }

                GlassPanel {
                    Layout.fillWidth: true
                    implicitHeight: maintenanceColumn.implicitHeight + DesignMetrics.space32
                    ColumnLayout {
                        id: maintenanceColumn
                        anchors.fill: parent
                        spacing: DesignMetrics.space8
                        Text { Layout.fillWidth: true; text: "Maintenance"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.sectionTitleText; font.weight: Font.DemiBold }
                        RowLayout { Layout.fillWidth: true; MaterialIcon { text: "backup"; color: ThemeRoles.textSecondary; fontStyle: Tokens.font.icon.medium } Text { Layout.fillWidth: true; text: "Last backup"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText } Text { text: root.overview.last_backup ?? "No backup yet"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; elide: Text.ElideLeft } }
                        RowLayout { Layout.fillWidth: true; MaterialIcon { text: "system_update"; color: ThemeRoles.textSecondary; fontStyle: Tokens.font.icon.medium } Text { Layout.fillWidth: true; text: "Integration"; color: ThemeRoles.textSecondary; font.pixelSize: DesignMetrics.bodyText } Text { text: root.overview.last_update ?? root.backend.moduleData("updates").state ?? "Not checked"; color: ThemeRoles.textPrimary; font.pixelSize: DesignMetrics.bodyText; elide: Text.ElideLeft } }
                    }
                }
            }
        }
    }
}
