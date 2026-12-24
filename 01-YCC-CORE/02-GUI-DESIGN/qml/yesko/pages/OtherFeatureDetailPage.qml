pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.pages
import qs.modules.yesko.components
import qs.services

PageBase {
    id: root

    required property var backend
    required property string featureKey
    property var card: OtherFeatureCatalog.defaultFor(root.featureKey)
    property string draftTitle: ""
    property string draftSummary: ""
    property string draftFolder: ""
    property string draftDetails: ""
    property bool loaded: false
    property string savedText: ""
    readonly property bool savePending: root.backend.featureDrafts[root.featureKey]?.state === "saving"
    property string saveError: ""
    readonly property bool hasCompactControl: ["power", "nextdns", "y-editor"].includes(root.featureKey)
    readonly property var batteryData: backend.moduleData("battery")
    readonly property string batteryMode: batteryData.mode ?? (batteryData.auto_mode === true ? "auto" : batteryData.full_mode === true ? "full" : batteryData.end_threshold !== undefined ? "safe" : "unknown")
    readonly property var networkData: backend.moduleData("network")
    readonly property var dnsData: networkData.dns ?? ({})
    readonly property bool dnsManaged: dnsData.managed === true
    readonly property var toolsData: backend.moduleData("tools")
    readonly property bool yEditorAvailable: toolsData.tools?.y_editor === true
    readonly property bool yEditorEnabled: toolsData.y_editor_enabled === true

    title: root.card.title ?? "Feature"
    isSubPage: true

    function load(raw: string): void {
        const cards = OtherFeatureCatalog.normalized(raw ? JSON.parse(raw) : []);
        const found = cards.find(value => value.key === root.featureKey) ?? OtherFeatureCatalog.defaultFor(root.featureKey);
        root.card = found;
        root.draftTitle = String(found.title ?? "");
        root.draftSummary = String(found.summary ?? "");
        root.draftFolder = String(found.folder ?? "");
        root.draftDetails = String(found.details ?? "");
        root.savedText = raw;
        root.loaded = true;
        root.saveError = "";
        const pending = root.backend.featureDrafts[root.featureKey];
        if (pending) {
            const draft = JSON.parse(pending.params.value);
            root.draftTitle = draft.title;
            root.draftSummary = draft.summary;
            root.draftFolder = draft.folder;
            root.draftDetails = draft.details;
            root.savedText = pending.params.expected;
            root.saveError = pending.error;
        }
    }

    function persist(): void {
        if (!root.loaded)
            return;
        const value = { title: root.draftTitle.trim(), summary: root.draftSummary.trim(),
            folder: root.draftFolder.trim(), details: root.draftDetails.trim() };
        root.backend.queueFeatureDraft(root.featureKey, root.savedText, value);
        root.saveError = root.backend.featureDrafts[root.featureKey].error;
    }
    property Connections saveConnection: Connections {
        target: root.backend
        function onOperationFinished(): void {
            const result = root.backend.lastResult;
            if (result.module === "metadata" && result.dataset === "features" && result.key === root.featureKey) {
                if (result.ok === true)
                    root.loadSafely(result.content);
                else
                    root.saveError = result.error || "Feature information could not be saved; your draft remains here.";
            }
            const pending = root.backend.featureDrafts[root.featureKey];
            if (pending?.state === "failed")
                root.saveError = pending.error;
        }
    }

    function loadSafely(raw: string): void {
        try {
            root.load(raw);
        } catch (error) {
            root.loaded = false;
            root.saveError = "Saved feature information could not be read; defaults are shown.";
        }
    }

    function refreshControlStatus(): void {
        if (root.featureKey === "power")
            root.backend.refreshStatus("battery");
        else if (root.featureKey === "nextdns")
            root.backend.refreshStatus("network");
        else if (root.featureKey === "y-editor")
            root.backend.refreshStatus("tools");
    }

    function requestPowerMode(mode: string): void {
        const labels = {
            safe: ["Use Safe 80%?", "Enable the safe charge limit in firmware.", "Battery charging thresholds.", "Choose Full 100% or Auto mode here later."],
            full: ["Use Full 100%?", "Allow charging to the full battery limit.", "Battery charging thresholds.", "Safe 80% remains available here."],
            auto: ["Use Auto 100 → 80?", "Charge fully once, then return to Safe 80% protection.", "Battery thresholds and the auto-switch timer.", "Choose Safe 80% or Full 100% here later."]
        };
        const copy = labels[mode];
        if (!copy || root.backend.busy || root.batteryMode === mode)
            return;
        root.backend.requestConfirmation("battery", mode, {}, true, copy[0], copy[1], copy[2], copy[3]);
    }

    function requestNextDns(enabled: bool): void {
        if (root.backend.busy || root.dnsManaged === enabled)
            return;
        root.backend.requestConfirmation(
            "network", enabled ? "dns_on" : "dns_off", {}, true,
            enabled ? "Turn NextDNS on?" : "Turn NextDNS off?",
            enabled ? "Use encrypted NextDNS for system name resolution." : "Return to the normal system DNS configuration.",
            "The systemd-resolved DNS policy.",
            "The previous resolver state is saved before the change."
        );
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            visible: false
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            Layout.preferredHeight: 0
            Layout.minimumHeight: 0

            FileView {
                id: featureFile
                path: OtherFeatureCatalog.dataPath
                preload: true
                printErrors: false
                onLoaded: root.loadSafely(text())
                onLoadFailed: { root.loaded = false; root.saveError = "Feature information could not be read."; }
                onSaveFailed: root.saveError = "Feature information could not be saved."
            }
        }

        Loader {
            active: root.hasCompactControl
            visible: active
            Layout.fillWidth: true
            Layout.preferredHeight: item ? item.implicitHeight : 0
            sourceComponent: root.featureKey === "power" ? root.powerControl
                : root.featureKey === "nextdns" ? root.nextDnsControl
                : root.featureKey === "y-editor" ? root.yEditorControl
                : undefined
        }

        SectionHeader {
            first: true
            text: "Information"
        }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: titleCard.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: titleCard
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Title"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftTitle
                    leadingIcon: root.card.icon
                    enabled: !root.savePending
                    Accessible.name: "Feature title"
                    onTextEdited: {
                        root.draftTitle = text;
                        root.persist();
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: summaryCard.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: summaryCard
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Summary"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftSummary
                    leadingIcon: "short_text"
                    enabled: !root.savePending
                    Accessible.name: "Feature summary"
                    onTextEdited: {
                        root.draftSummary = text;
                        root.persist();
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: folderCard.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: folderCard
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Source folder"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftFolder
                    leadingIcon: "folder"
                    enabled: !root.savePending
                    Accessible.name: "Feature source folder"
                    onTextEdited: {
                        root.draftFolder = text;
                        root.persist();
                    }
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: detailsCard.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: detailsCard
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                StyledText { text: "Details"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                TextArea {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(120, contentHeight + Tokens.padding.medium)
                    text: root.draftDetails
                    placeholderText: "Feature details"
                    wrapMode: TextEdit.Wrap
                    enabled: !root.savePending
                    Accessible.name: "Feature details"
                    onTextEdited: {
                        root.draftDetails = text;
                        root.persist();
                    }
                }
            }
        }

        StyledText {
            visible: root.saveError.length > 0
            Layout.fillWidth: true
            text: root.saveError
            color: Colours.palette.m3error
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }

        TextButton {
            visible: root.saveError.length > 0 && !root.savePending
            text: "Discard draft and reload"
            type: TextButton.Text
            onClicked: {
                root.backend.discardFeatureDraft(root.featureKey);
                root.loaded = false;
                featureFile.reload();
            }
        }

        StyledText {
            Layout.fillWidth: true
            text: "Changes save automatically to the local feature file."
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }
    }

    property Component powerControl: Component {
        ColumnLayout {
            spacing: Tokens.spacing.extraSmall / 2

            SectionHeader { first: true; text: "Charging mode" }

            ConnectedRect {
                first: true
                last: true
                Layout.fillWidth: true
                implicitHeight: powerChoices.implicitHeight + Tokens.padding.largeIncreased * 2

                ColumnLayout {
                    id: powerChoices
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    ButtonGroup { id: chargingModes }

                    StyledText {
                        visible: typeof root.batteryData.capacity === "number"
                        Layout.fillWidth: true
                        text: `Battery: ${root.batteryData.capacity}% · ${root.batteryData.charging_state}`
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }

                    StyledText {
                        visible: root.batteryData.custom_policy_inactive === true || root.batteryData.charging_above_limit === true
                        Layout.fillWidth: true
                        text: root.batteryData.charging_above_limit === true
                              ? `The battery is charging above the ${root.batteryData.end_threshold}% limit.`
                              : "The firmware is ignoring the saved charge limit. Select Safe 80% to enable it."
                        color: Colours.palette.m3error
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }

                    StyledRadioButton {
                        text: "Safe 80%"
                        checked: root.batteryMode === "safe"
                        enabled: !root.backend.busy
                        ButtonGroup.group: chargingModes
                        onClicked: root.requestPowerMode("safe")
                    }
                    StyledText {
                        text: "Stops charging at 80%"
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                        Layout.leftMargin: 36
                    }
                    StyledRadioButton {
                        text: "Full 100%"
                        checked: root.batteryMode === "full"
                        enabled: !root.backend.busy
                        ButtonGroup.group: chargingModes
                        onClicked: root.requestPowerMode("full")
                    }
                    StyledText {
                        text: "Allow a full charge until changed"
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                        Layout.leftMargin: 36
                    }
                    StyledRadioButton {
                        text: "Auto 100 → 80"
                        checked: root.batteryMode === "auto"
                        enabled: !root.backend.busy
                        ButtonGroup.group: chargingModes
                        onClicked: root.requestPowerMode("auto")
                    }
                    StyledText {
                        text: "Charge fully once, then restore protection"
                        color: Colours.palette.m3onSurfaceVariant
                        font: Tokens.font.label.small
                        Layout.leftMargin: 36
                    }
                }
            }
        }
    }

    property Component nextDnsControl: Component {
        ColumnLayout {
            spacing: Tokens.spacing.extraSmall / 2

            SectionHeader { first: true; text: "DNS" }
            StableToggleRow {
                first: true
                last: true
                text: "NextDNS"
                subtext: root.dnsManaged ? "On" : "Off"
                checked: root.dnsManaged
                enabled: !root.backend.busy
                onToggled: value => root.requestNextDns(value)
            }
        }
    }

    property Component yEditorControl: Component {
        ColumnLayout {
            spacing: Tokens.spacing.extraSmall / 2

            SectionHeader { first: true; text: "Screenshot editor" }
            StableToggleRow {
                first: true
                last: true
                text: "Use Y Editor"
                subtext: !root.yEditorAvailable ? "Y Editor is not built" : root.yEditorEnabled ? "On · screenshots open in Y Editor" : "Off · screenshots open in standard Swappy"
                checked: root.yEditorEnabled
                enabled: root.yEditorAvailable && !root.backend.busy
                onToggled: value => root.backend.runAction("tools", "y_editor_set", { enabled: value ? "true" : "false" })
            }
        }
    }

    Component.onCompleted: {
        if (featureFile.loaded && featureFile.text().length)
            root.loadSafely(featureFile.text());

        root.refreshControlStatus();
    }
}
