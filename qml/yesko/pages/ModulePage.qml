pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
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
    property bool snippetEditorOpen: false
    title: pageTitle

    function pageActivated(): void { backend.refreshStatus(moduleKey); }

    readonly property var data: backend.moduleData(moduleKey)

    function runActionModel(modelData: var) {
        const target = modelData.module ?? root.moduleKey;
        if (modelData.action === "calibrate")
            root.backend.runAction(target, modelData.action, {});
        else if (modelData.dangerous)
            root.backend.requestConfirmation(target, modelData.action, {}, modelData.privileged === true, modelData.confirmTitle ?? "Confirm action", modelData.confirmText ?? modelData.description ?? "Review this action before continuing.", modelData.confirmImpact ?? "System settings may change.", modelData.confirmRollback ?? "A previous state may not be recoverable.");
        else if (modelData.privileged)
            root.backend.requestAuth(target, modelData.action, {}, false);
        else
            root.backend.runAction(target, modelData.action, {});
    }

    readonly property int batteryPercent: Number(root.data.capacity ?? root.data.percent ?? 0)
    readonly property string batteryChargingText: root.data.charging_state ?? (root.data.charging === true ? "Charging" : "Discharging")
    readonly property string batteryModeText: root.data.full_mode === true ? "Full 100%" : root.data.auto_mode === true ? "Auto 100 → 80" : "Safe 80%"
    readonly property bool safeModeActive: root.data.full_mode !== true && root.data.auto_mode !== true && Number(root.data.end_threshold ?? 80) === 80

    function downloadExtras(): string {
        const subs = backend.formValue("downloads", "subs") === "true";
        const thumbnail = backend.formValue("downloads", "thumbnail") === "true";
        const cover = backend.formValue("downloads", "cover") === "true";
        if (cover && thumbnail) return "cover-thumbnail";
        if (thumbnail && subs) return "thumbnail-subs";
        if (cover) return "cover";
        if (subs) return "subs";
        return "none";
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

                SectionHeader { first: true; text: "Battery" }
                InfoRow {
                    first: true
                    label: "Charge"
                    subtext: root.batteryChargingText
                    icon: root.batteryChargingText === "Charging" ? "battery_charging_full" : "battery_full"
                    iconColour: root.safeModeActive ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                    value: root.batteryPercent > 0 ? root.batteryPercent + "%" : "—"
                }
                InfoRow {
                    label: "Charging mode"
                    subtext: root.safeModeActive ? "Battery protection enabled" : "Battery protection changed"
                    icon: "battery_saver"
                    value: root.batteryModeText
                }
                InfoRow {
                    last: true
                    label: "80% protection"
                    icon: "verified_user"
                    value: root.safeModeActive ? "Enabled" : "Disabled"
                }

                SectionHeader { text: "Automation" }
                ActionRow {
                    first: true
                    last: true
                    label: "Auto-switch timer"
                    description: "Return to 80% protection after reaching full charge"
                    icon: "timer"
                    buttonText: "Install"
                    dangerous: true
                    actionEnabled: !root.backend.busy
                    onTriggered: root.runActionModel(root.actions[3])
                }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey !== "battery" && root.moduleKey !== "hotkeys"
            sourceComponent: SectionHeader { first: true; text: "Status" }
        }
        InfoRow {
            visible: root.moduleKey !== "battery" && root.moduleKey !== "hotkeys"
            first: true
            label: "Health"
            icon: root.data.health === "fail" ? "error" : root.data.health === "warn" ? "warning" : "check_circle"
            value: root.data.health ?? "Loading…"
            iconColour: root.data.health === "fail" ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        }
        InfoRow { visible: root.moduleKey !== "battery" && root.moduleKey !== "hotkeys"; last: true; label: "State"; icon: "info"; value: root.data.state ?? "Unknown" }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "network"
            sourceComponent: ColumnLayout {
                SectionHeader { text: "Current security status" }
                InfoRow { first: true; label: "Managed DNS"; icon: "dns"; value: root.data.dns?.output ?? (root.data.dns?.state ?? "Unknown") }
                InfoRow { label: "DNS health"; icon: root.data.dns?.ok ? "check_circle" : "error"; value: root.data.dns?.ok ? "Working" : "Needs attention" }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "touchpad"
            sourceComponent: StableToggleRow {
                first: true
                last: true
                text: "Touchpad gestures"
                subtext: "Raw event reader; blocks while idle"
                checked: root.data.enabled === true
                enabled: !root.backend.busy
                onToggled: nextChecked => root.backend.runAction("touchpad", nextChecked ? "enable" : "disable", {})
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "media"
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.extraSmall / 2
                StableToggleRow {
                    first: true
                    text: "Floating lyrics"
                    subtext: "Show lyrics in the detached overlay"
                    checked: root.data.floating_visible === true
                    enabled: !root.backend.busy
                    onToggled: nextChecked => root.backend.runAction("media", nextChecked ? "show" : "hide", {})
                }
                StableToggleRow {
                    last: true
                    text: "Solid background"
                    subtext: "Turn off for transparent floating lyrics"
                    checked: root.data.transparent_background === false
                    enabled: !root.backend.busy
                    onToggled: nextChecked => root.backend.runAction("media", nextChecked ? "background_on" : "background_off", {})
                }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "hotkeys"
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.large

                StyledClippingRect {
                    Layout.fillWidth: true
                    implicitHeight: 300
                    color: Colours.tPalette.m3surfaceContainer
                    radius: Tokens.rounding.large

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.small
                        StyledText { text: "Pointer movement"; font: Tokens.font.title.large }
                        StyledText { text: "Tune how quickly the pointer responds to movement"; color: Colours.palette.m3onSurfaceVariant; font: Tokens.font.body.small }
                        PointerCurve { id: pointerCurve; Layout.fillWidth: true; backend: root.backend; enabled: !root.backend.busy }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small
                    IconTextButton { Layout.fillWidth: true; icon: "auto_awesome"; text: "Adaptive"; font: Tokens.font.body.large; isRound: true; shapeMorph: true; type: IconTextButton.Tonal; checked: pointerCurve.profile === "adaptive"; enabled: !root.backend.busy; onClicked: root.backend.runAction("touchpad", "pointer_set", { profile: "adaptive", sensitivity: root.backend.formValue("pointer", "sensitivity", "0.30") }) }
                    IconTextButton { Layout.fillWidth: true; icon: "straight"; text: "Precise 1:1"; font: Tokens.font.body.large; isRound: true; shapeMorph: true; type: IconTextButton.Tonal; checked: pointerCurve.profile === "flat"; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("pointer", "profile", "flat"); root.backend.setFormValue("pointer", "sensitivity", "1.00"); root.backend.runAction("touchpad", "pointer_set", { profile: "flat", sensitivity: "1.0" }); } }
                    TextButton { text: "Reset"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("pointer", "profile", "flat"); root.backend.setFormValue("pointer", "sensitivity", "1.00"); root.backend.runAction("touchpad", "pointer_set", { profile: "flat", sensitivity: "1.0" }); } }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall / 2
                    SectionHeader { text: "Input controls" }
                    StableToggleRow { first: true; text: "Text hotkeys"; subtext: root.data.enabled === true ? "Enabled" : "Disabled"; checked: root.data.enabled === true; enabled: !root.backend.busy; onToggled: nextChecked => root.backend.runAction("hotkeys", nextChecked ? "enable" : "disable", {}) }
                    StableToggleRow { last: true; text: "Touchpad gestures"; subtext: root.backend.moduleData("touchpad").enabled === true ? "Enabled" : "Disabled"; checked: root.backend.moduleData("touchpad").enabled === true; enabled: !root.backend.busy; onToggled: nextChecked => root.backend.runAction("touchpad", nextChecked ? "enable" : "disable", {}) }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall / 2
                    SectionHeader { text: "Scroll" }
                    ConnectedRect {
                        first: true
                        last: true
                        implicitHeight: scrollColumn.implicitHeight + Tokens.padding.medium * 2
                        ColumnLayout {
                            id: scrollColumn
                            anchors.fill: parent
                            anchors.margins: Tokens.padding.largeIncreased
                            SliderRow {
                                id: scrollSlider
                                icon: "swap_vert"
                                label: "Scroll speed"
                                value: Math.max(0, Math.min(1, (Number(root.backend.moduleData("touchpad").pointer?.scroll_factor ?? root.backend.formValue("pointer", "scroll_factor", "0.30")) - 0.1) / 1.9))
                                valueLabel: Number(root.backend.moduleData("touchpad").pointer?.scroll_factor ?? root.backend.formValue("pointer", "scroll_factor", "0.30")).toFixed(2) + "×"
                                enabled: !root.backend.busy
                                onMoved: v => root.backend.setFormValue("pointer", "scroll_factor", (0.1 + v * 1.9).toFixed(2))
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                TextButton { text: "Apply"; type: TextButton.Filled; enabled: !root.backend.busy; onClicked: root.backend.runAction("touchpad", "scroll_set", { factor: root.backend.formValue("pointer", "scroll_factor", "0.30") }) }
                                TextButton { text: "Reset"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("pointer", "scroll_factor", "0.30"); root.backend.runAction("touchpad", "scroll_set", { factor: "0.30" }); } }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall / 2
                    SectionHeader { text: "Saved snippets" }
                    Repeater {
                        model: root.data.snippets ?? []
                        delegate: ConnectedRect {
                            required property var modelData
                            Layout.fillWidth: true
                            implicitHeight: snippetRow.implicitHeight + Tokens.padding.small * 2
                            RowLayout {
                                id: snippetRow
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.small
                                StyledText { text: "Alt+" + modelData.key; Layout.preferredWidth: 64 }
                                StyledText { text: modelData.text; elide: Text.ElideRight; Layout.fillWidth: true }
                                TextButton { text: "Edit"; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("hotkeys", "key", modelData.key); root.backend.setFormValue("hotkeys", "text", modelData.text); root.backend.setFormValue("hotkeys", "id", modelData.id); root.snippetEditorOpen = true; } }
                                TextButton { text: "Delete"; enabled: !root.backend.busy; onClicked: root.backend.requestConfirmation("hotkeys", "snippet_delete", { id: modelData.id }, false, "Delete saved snippet?", "This removes the selected snippet from the Alt+" + modelData.key + " binding.", "Only this snippet file will be deleted.", "Deletion is not automatically reversible; recreate it with Save.") }
                            }
                        }
                    }
                    TextButton { text: "+ Add snippet"; type: TextButton.Tonal; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("hotkeys", "key", ""); root.backend.setFormValue("hotkeys", "text", ""); root.backend.setFormValue("hotkeys", "id", ""); root.snippetEditorOpen = true; } }
                    Loader {
                        Layout.fillWidth: true
                        active: root.snippetEditorOpen
                        sourceComponent: ConnectedRect {
                            implicitHeight: editorColumn.implicitHeight + Tokens.padding.large * 2
                            ColumnLayout {
                                id: editorColumn
                                anchors.fill: parent
                                anchors.margins: Tokens.padding.large
                                StyledText { text: "Snippet editor"; font: Tokens.font.title.small }
                                StyledText { text: "Hotkey"; color: Colours.palette.m3onSurfaceVariant }
                                StyledTextField { id: snippetKey; Layout.fillWidth: true; text: root.backend.formValue("hotkeys", "key"); placeholderText: "A–Z, 0–9 or F1–F12"; leadingIcon: "keyboard"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("hotkeys", "key", text) }
                                StyledText { text: "Snippet text"; color: Colours.palette.m3onSurfaceVariant }
                                StyledTextField { id: snippetText; Layout.fillWidth: true; text: root.backend.formValue("hotkeys", "text"); placeholderText: "Text inserted by the hotkey"; leadingIcon: "notes"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("hotkeys", "text", text) }
                                RowLayout {
                                    Layout.alignment: Qt.AlignRight
                                    TextButton { text: "Cancel"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: root.snippetEditorOpen = false }
                                    TextButton { text: "Save"; type: TextButton.Filled; enabled: snippetKey.text.length > 0 && snippetText.text.length > 0 && !root.backend.busy; onClicked: { root.backend.runAction("hotkeys", "snippet_save", { key: snippetKey.text, text: snippetText.text, id: root.backend.formValue("hotkeys", "id") }); root.snippetEditorOpen = false; } }
                                }
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall / 2
                    SectionHeader { text: "Diagnostics" }
                    Repeater {
                        model: root.actions
                        delegate: ActionRow {
                            required property var modelData
                            required property int index
                            visible: index < 3
                            first: index === 0
                            last: index === 2
                            label: modelData.label
                            description: modelData.description ?? ""
                            icon: modelData.icon ?? "play_arrow"
                            buttonText: modelData.buttonText ?? modelData.label
                            actionEnabled: !root.backend.busy
                            onTriggered: root.runActionModel(modelData)
                        }
                    }
                }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "media"
            sourceComponent: ColumnLayout {
                SectionHeader { text: "New download" }
                StyledText { text: "Video URL"; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField { id: mediaUrl; Layout.fillWidth: true; text: root.backend.formValue("downloads", "url"); placeholderText: "https://…"; leadingIcon: "link"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("downloads", "url", text) }
                StyledText { visible: mediaUrl.text.length > 0 && !/^https?:\/\/[^\\s]+$/.test(mediaUrl.text); text: "This video link is not valid."; color: Colours.palette.m3error; font: Tokens.font.label.small }
                StyledText { text: "Type and quality"; color: Colours.palette.m3onSurfaceVariant }
                RowLayout {
                    Layout.fillWidth: true
                    ComboBox { id: mediaType; Layout.fillWidth: true; model: ["Video", "Audio", "Playlist"]; currentIndex: root.backend.formValue("downloads", "type") === "audio" ? 1 : root.backend.formValue("downloads", "type") === "playlist" ? 2 : 0; enabled: !root.backend.busy; onActivated: root.backend.setFormValue("downloads", "type", ["video", "audio", "playlist"][currentIndex]) }
                    ComboBox { id: mediaQuality; Layout.fillWidth: true; model: ["Best", "1080p", "720p", "480p"]; currentIndex: Math.max(0, model.indexOf(root.backend.formValue("downloads", "quality"))); enabled: !root.backend.busy; onActivated: root.backend.setFormValue("downloads", "quality", model[currentIndex]) }
                }
                RowLayout {
                    CheckBox { text: "Subtitles"; checked: root.backend.formValue("downloads", "subs") === "true"; enabled: !root.backend.busy; onToggled: root.backend.setFormValue("downloads", "subs", checked ? "true" : "false") }
                    CheckBox { text: "Thumbnail"; checked: root.backend.formValue("downloads", "thumbnail") === "true"; enabled: !root.backend.busy; onToggled: root.backend.setFormValue("downloads", "thumbnail", checked ? "true" : "false") }
                    CheckBox { text: "Cover image"; checked: root.backend.formValue("downloads", "cover") === "true"; enabled: !root.backend.busy; onToggled: root.backend.setFormValue("downloads", "cover", checked ? "true" : "false") }
                }
                StyledText { text: "Save folder"; color: Colours.palette.m3onSurfaceVariant }
                RowLayout {
                    Layout.fillWidth: true
                    StyledTextField { id: mediaOutput; Layout.fillWidth: true; text: root.backend.formValue("downloads", "output"); placeholderText: "Default: ~/Downloads"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("downloads", "output", text) }
                    TextButton { text: "Choose folder"; enabled: !root.backend.busy; onClicked: mediaPicker.open() }
                }
                TextButton { text: "Start download"; type: TextButton.Filled; enabled: /^https?:\/\/[^\s]+$/.test(mediaUrl.text) && !root.backend.busy; onClicked: root.backend.runTask("downloads", "download", { url: mediaUrl.text, output: mediaOutput.text, mode: mediaType.currentIndex === 1 ? "audio-m4a" : mediaType.currentIndex === 2 ? "playlist" : mediaQuality.currentIndex === 0 ? "video-best" : mediaQuality.currentIndex === 1 ? "video-1080" : mediaQuality.currentIndex === 2 ? "video-720" : "video-480", extras: root.downloadExtras() }) }
                FolderDialog { id: mediaPicker; title: "Select save folder"; onAccepted: { mediaOutput.text = decodeURIComponent(selectedFolder.toString().replace("file://", "")); root.backend.setFormValue("downloads", "output", mediaOutput.text) } }
            }
        }

        SectionHeader { visible: root.moduleKey !== "battery" && root.moduleKey !== "hotkeys"; text: "Actions" }
        Repeater {
            visible: root.moduleKey !== "battery" && root.moduleKey !== "hotkeys"
            model: root.actions
            ActionRow {
                required property var modelData
                required property int index
                visible: root.moduleKey !== "battery" && root.moduleKey !== "hotkeys"
                first: index === 0
                last: index === root.actions.length - 1
                label: modelData.label
                description: modelData.description ?? ""
                icon: modelData.icon ?? "play_arrow"
                buttonText: modelData.buttonText ?? modelData.label
                dangerous: modelData.dangerous === true
                actionEnabled: !root.backend.busy
                onTriggered: {
                    root.runActionModel(modelData);
                }
            }
        }

        OutputCard { backend: root.backend; moduleName: root.moduleKey }
    }

    Component.onCompleted: pageActivated()
}
