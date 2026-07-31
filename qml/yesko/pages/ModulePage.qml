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
    title: pageTitle

    readonly property var data: backend.moduleData(moduleKey)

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

        SectionHeader { first: true; text: "Status" }
        InfoRow {
            first: true
            label: "Health"
            icon: root.data.health === "fail" ? "error" : root.data.health === "warn" ? "warning" : "check_circle"
            value: root.data.health ?? "Loading…"
            iconColour: root.data.health === "fail" ? Colours.palette.m3error : Colours.palette.m3onSurfaceVariant
        }
        InfoRow { last: true; label: "State"; icon: "info"; value: root.data.state ?? "Unknown" }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "battery"
            sourceComponent: ColumnLayout {
                SectionHeader { text: "Battery now" }
                InfoRow { first: true; label: "Charge"; icon: "battery_std"; value: (root.data.capacity ?? root.data.percent ?? "—") + (root.data.capacity !== undefined || root.data.percent !== undefined ? "%" : "") }
                InfoRow { label: "Charging"; icon: "power"; value: root.data.charging_state ?? (root.data.charging === true ? "Charging" : "Not charging") }
                InfoRow { label: "80% protection"; icon: "battery_5_bar"; value: root.data.end_threshold === 80 ? "Enabled" : "Disabled" }
                InfoRow { label: "Active mode"; icon: "tune"; value: root.data.full_mode === true ? "100% mode" : root.data.auto_mode === true ? "100% then 80%" : "80% protection" }
                InfoRow { last: true; label: "Auto mode"; icon: "autorenew"; value: root.data.auto_mode === true ? "Enabled" : "Disabled" }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "network"
            sourceComponent: ColumnLayout {
                SectionHeader { text: "Current security status" }
                InfoRow { first: true; label: "Managed DNS"; icon: "dns"; value: root.data.dns?.output ?? (root.data.dns?.state ?? "Unknown") }
                InfoRow { label: "DNS health"; icon: root.data.dns?.ok ? "check_circle" : "error"; value: root.data.dns?.ok ? "Working" : "Needs attention" }
                InfoRow { last: true; label: "Sudo timeout"; icon: "schedule"; value: root.data.sudo?.output ?? (root.data.sudo?.state ?? "Unknown") }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "touchpad"
            sourceComponent: ToggleRow {
                first: true
                last: true
                text: "Touchpad gestures"
                subtext: "Raw event reader; blocks while idle"
                checked: root.data.enabled === true
                enabled: !root.backend.busy
                onToggled: root.backend.runAction("touchpad", checked ? "enable" : "disable", {})
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "media"
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.extraSmall / 2
                ToggleRow {
                    first: true
                    text: "Floating lyrics"
                    subtext: "Show lyrics in the detached overlay"
                    checked: root.data.floating_visible === true
                    enabled: !root.backend.busy
                    onToggled: root.backend.runAction("media", checked ? "show" : "hide", {})
                }
                ToggleRow {
                    last: true
                    text: "Solid background"
                    subtext: "Turn off for transparent floating lyrics"
                    checked: root.data.transparent_background === false
                    enabled: !root.backend.busy
                    onToggled: root.backend.runAction("media", checked ? "background_on" : "background_off", {})
                }
            }
        }

        Loader {
            Layout.fillWidth: true
            active: root.moduleKey === "hotkeys"
            sourceComponent: ColumnLayout {
                spacing: Tokens.spacing.small

                ToggleRow {
                    first: true
                    text: "Text hotkeys"
                    subtext: "Enable or disable the persistent Hyprland bindings"
                    checked: root.data.enabled === true
                    enabled: !root.backend.busy
                    onToggled: root.backend.runAction("hotkeys", checked ? "enable" : "disable", {})
                }

                ToggleRow {
                    last: true
                    text: "Touchpad gestures"
                    subtext: "Enable or disable gesture controls"
                    checked: root.backend.moduleData("touchpad").enabled === true
                    enabled: !root.backend.busy
                    onToggled: root.backend.runAction("touchpad", checked ? "enable" : "disable", {})
                }

                SectionHeader { text: "Pointer movement" }
                PointerCurve { id: pointerCurve; backend: root.backend; enabled: !root.backend.busy }
                RowLayout {
                    Layout.fillWidth: true
                    TextButton { text: "Apply adaptive curve"; type: TextButton.Filled; enabled: !root.backend.busy; onClicked: root.backend.runAction("touchpad", "pointer_set", { profile: "adaptive", sensitivity: root.backend.formValue("pointer", "sensitivity", "0.30") }) }
                    TextButton { text: "Use precise 1:1"; type: TextButton.Tonal; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("pointer", "profile", "flat"); root.backend.setFormValue("pointer", "sensitivity", "1.00"); root.backend.runAction("touchpad", "pointer_set", { profile: "flat", sensitivity: "1.0" }); } }
                    TextButton { text: "Reset"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("pointer", "profile", "flat"); root.backend.setFormValue("pointer", "sensitivity", "1.00"); root.backend.runAction("touchpad", "pointer_set", { profile: "flat", sensitivity: "1.0" }); } }
                }
                SectionHeader { text: "Scroll movement" }
                ScrollCurve { id: scrollCurve; backend: root.backend; enabled: !root.backend.busy }
                RowLayout {
                    Layout.fillWidth: true
                    TextButton { text: "Apply scroll speed"; type: TextButton.Filled; enabled: !root.backend.busy; onClicked: root.backend.runAction("touchpad", "scroll_set", { factor: root.backend.formValue("pointer", "scroll_factor", "0.30") }) }
                    TextButton { text: "Reset scroll"; type: TextButton.Text; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("pointer", "scroll_factor", "0.30"); root.backend.runAction("touchpad", "scroll_set", { factor: "0.30" }); } }
                }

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
                            TextButton { text: "Edit"; enabled: !root.backend.busy; onClicked: { root.backend.setFormValue("hotkeys", "key", modelData.key); root.backend.setFormValue("hotkeys", "text", modelData.text); root.backend.setFormValue("hotkeys", "id", modelData.id); } }
                            TextButton { text: "Delete"; enabled: !root.backend.busy; onClicked: root.backend.requestConfirmation("hotkeys", "snippet_delete", { id: modelData.id }, false, "Delete saved snippet?", "This removes the selected snippet from the Alt+" + modelData.key + " binding.", "Only this snippet file will be deleted.", "Deletion is not automatically reversible; recreate it with Save.") }
                        }
                    }
                }
                StyledText { text: "Hotkey"; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField { id: snippetKey; Layout.fillWidth: true; text: root.backend.formValue("hotkeys", "key"); placeholderText: "A–Z, 0–9 or F1–F12"; leadingIcon: "keyboard"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("hotkeys", "key", text) }
                StyledText { text: "Snippet text"; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField { id: snippetText; Layout.fillWidth: true; text: root.backend.formValue("hotkeys", "text"); placeholderText: "Text inserted by the hotkey"; leadingIcon: "notes"; enabled: !root.backend.busy; onTextEdited: root.backend.setFormValue("hotkeys", "text", text) }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    TextButton {
                        text: "Clear edit"
                        type: TextButton.Text
                        enabled: !root.backend.busy
                        onClicked: root.backend.setFormValue("hotkeys", "id", "")
                    }
                    TextButton {
                        text: "Save"
                        type: TextButton.Filled
                        enabled: snippetKey.text.length > 0 && snippetText.text.length > 0 && !root.backend.busy
                        onClicked: root.backend.runAction("hotkeys", "snippet_save", { key: snippetKey.text, text: snippetText.text, id: root.backend.formValue("hotkeys", "id") })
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

        SectionHeader { text: "Actions" }
        Repeater {
            model: root.actions
            ActionRow {
                required property var modelData
                required property int index
                first: index === 0
                last: index === root.actions.length - 1
                label: modelData.label
                description: modelData.description ?? ""
                icon: modelData.icon ?? "play_arrow"
                buttonText: modelData.buttonText ?? modelData.label
                dangerous: modelData.dangerous === true
                actionEnabled: !root.backend.busy
                onTriggered: {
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
            }
        }

        OutputCard { backend: root.backend; moduleName: root.moduleKey }
    }

    Component.onCompleted: backend.refreshStatus(moduleKey)
}
