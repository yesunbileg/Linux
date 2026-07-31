pragma ComponentBehavior: Bound

import QtQuick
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
                    last: true
                    text: "Text hotkeys"
                    subtext: "Enable or disable the persistent Hyprland bindings"
                    checked: root.data.enabled === true
                    enabled: !root.backend.busy
                    onToggled: root.backend.runAction("hotkeys", checked ? "enable" : "disable", {})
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
                buttonText: modelData.privileged ? "Authorize" : "Run"
                dangerous: modelData.dangerous === true
                actionEnabled: !root.backend.busy
                onTriggered: {
                    if (modelData.action === "calibrate")
                        root.backend.runAction(root.moduleKey, modelData.action, {});
                    else if (modelData.dangerous)
                        root.backend.requestConfirmation(root.moduleKey, modelData.action, {}, modelData.privileged === true, modelData.confirmTitle ?? "Confirm action", modelData.confirmText ?? modelData.description ?? "Review this action before continuing.", modelData.confirmImpact ?? "System settings may change.", modelData.confirmRollback ?? "A previous state may not be recoverable.");
                    else if (modelData.privileged)
                        root.backend.requestAuth(root.moduleKey, modelData.action, {}, false);
                    else
                        root.backend.runAction(root.moduleKey, modelData.action, {});
                }
            }
        }

        OutputCard { backend: root.backend }
    }

    Component.onCompleted: backend.refreshStatus(moduleKey)
}
