pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    required property string moduleKey
    required property string pageTitle
    property list<var> actions
    property bool technicalExpanded
    title: pageTitle

    readonly property var data: backend.moduleData(moduleKey)
    readonly property int batteryPercent: Number(data.capacity ?? data.percent ?? 0)
    readonly property string batteryMode: data.full_mode === true ? "full" : data.auto_mode === true ? "auto" : "safe"
    readonly property var dns: data.dns ?? ({})
    readonly property bool dnsManaged: dns.managed === true
    readonly property bool dnsHealthy: data.health === "pass" && dns.ok !== false
    readonly property string technicalText: data.technicalDetails ?? data.output ?? dns.technicalDetails ?? dns.output ?? ""
    readonly property bool timerActive: /auto-switch timer:\s*active/i.test(technicalText)

    function pageActivated(): void { backend.refreshStatus(moduleKey); }

    function actionNamed(name: string): var { return actions.find(item => item.action === name) ?? ({}); }

    function request(modelData: var): void {
        if (!modelData.action) return;
        if (modelData.dangerous)
            backend.requestConfirmation(moduleKey, modelData.action, {}, modelData.privileged === true,
                modelData.confirmTitle ?? "Continue?", modelData.confirmText ?? modelData.description,
                modelData.confirmImpact ?? "System settings may change.", modelData.confirmRollback ?? "You can change this again later.");
        else if (modelData.privileged)
            backend.requestAuth(moduleKey, modelData.action, {}, false);
        else
            backend.runAction(moduleKey, modelData.action, {});
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "battery"
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.extraSmall / 2
                SectionHeader { first: true; text: "Battery status" }
                InfoRow {
                    first: true; last: true
                    label: root.data.charging_state ?? "Battery"
                    subtext: root.batteryMode === "safe" ? "Battery protection is active" : root.batteryMode === "auto" ? "Returns to protection after full charge" : "Full charging is allowed"
                    icon: root.data.charging_state === "Charging" ? "battery_charging_full" : "battery_full"
                    iconColour: root.batteryMode === "safe" ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                    value: root.batteryPercent > 0 ? root.batteryPercent + "%" : "—"
                }

                SectionHeader { text: "Charging mode" }
                ConnectedRect {
                    Layout.fillWidth: true
                    implicitHeight: choices.implicitHeight + Tokens.padding.largeIncreased * 2
                    ColumnLayout {
                        id: choices
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.largeIncreased
                        spacing: Tokens.spacing.medium
                        ButtonGroup { id: chargingModes }
                        StyledRadioButton { text: "Safe 80%"; checked: root.batteryMode === "safe"; enabled: !root.backend.busy; ButtonGroup.group: chargingModes; onClicked: if (root.batteryMode !== "safe") root.request(root.actionNamed("safe")) }
                        StyledText { text: "Best for everyday battery health"; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small; Layout.leftMargin: 36 }
                        StyledRadioButton { text: "Full 100%"; checked: root.batteryMode === "full"; enabled: !root.backend.busy; ButtonGroup.group: chargingModes; onClicked: if (root.batteryMode !== "full") root.request(root.actionNamed("full")) }
                        StyledText { text: "Allow a full charge until changed"; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small; Layout.leftMargin: 36 }
                        StyledRadioButton { text: "Auto 100 → 80"; checked: root.batteryMode === "auto"; enabled: !root.backend.busy; ButtonGroup.group: chargingModes; onClicked: if (root.batteryMode !== "auto") root.request(root.actionNamed("auto")) }
                        StyledText { text: "Charge fully once, then restore protection"; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.label.small; Layout.leftMargin: 36 }
                    }
                }

                SectionHeader { text: "Auto-switch" }
                ActionRow {
                    first: true; last: true
                    label: "Auto-switch timer"
                    description: root.timerActive ? "Active · monitors charging in the background" : "Install the timer used by Auto mode"
                    icon: "timer"
                    buttonText: root.timerActive ? "Active" : "Install"
                    actionEnabled: !root.timerActive && !root.backend.busy
                    onTriggered: root.request(root.actionNamed("install_timer"))
                }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "network"
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.extraSmall / 2
                SectionHeader { first: true; text: "Protection" }
                InfoRow {
                    first: true; last: true
                    label: root.dnsManaged ? (root.dns.provider ? "Protected by " + root.dns.provider : "Managed DNS is enabled") : "Using system DNS"
                    subtext: root.dnsManaged ? (root.dnsHealthy ? "DNS protection is working" : "DNS needs attention") : "Managed DNS is off"
                    icon: root.dnsManaged && root.dnsHealthy ? "verified_user" : root.dnsManaged ? "warning" : "shield"
                    iconColour: root.dnsManaged && root.dnsHealthy ? Colours.palette.m3primary : root.dnsManaged ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
                    value: root.dnsManaged && root.dnsHealthy ? "Protected" : root.dnsManaged ? "Check needed" : "Off"
                }

                StableToggleRow {
                    text: "Managed DNS"
                    subtext: root.dnsManaged ? "Use protected " + (root.dns.provider ?? "managed") + " DNS" : "Use the normal system resolver"
                    checked: root.dnsManaged
                    enabled: !root.backend.busy
                    onToggled: value => root.request(root.actionNamed(value ? "dns_on" : "dns_off"))
                }
                ActionRow { label: "Test DNS"; description: "Check the current resolver and protection"; icon: "fact_check"; buttonText: "Test"; actionEnabled: !root.backend.busy; onTriggered: root.request(root.actionNamed("dns_check")) }

                SectionHeader { text: "Recovery" }
                ActionRow { first: true; last: true; label: "Previous DNS configuration"; description: "Restore the last saved resolver settings"; icon: "settings_backup_restore"; buttonText: "Restore"; dangerous: true; actionEnabled: !root.backend.busy; onTriggered: root.request(root.actionNamed("dns_rollback")) }
            }
        }

        TextButton {
            visible: root.technicalText.length > 0
            text: root.technicalExpanded ? "Hide technical details" : "Technical details"
            type: TextButton.Text
            Layout.topMargin: Tokens.spacing.medium
            onClicked: root.technicalExpanded = !root.technicalExpanded
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.technicalExpanded
            text: root.technicalText
            wrapMode: Text.WrapAnywhere
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }

        OutputCard { backend: root.backend; moduleName: root.moduleKey }
    }

    Component.onCompleted: pageActivated()
}
