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
            active: root.moduleKey === "touchpad"
            sourceComponent: ToggleRow {
                first: true
                last: true
                text: "Touchpad gestures"
                subtext: "Raw event reader; blocks while idle"
                checked: root.data.enabled === true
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
                    onToggled: root.backend.runAction("media", checked ? "show" : "hide", {})
                }
                ToggleRow {
                    last: true
                    text: "Solid background"
                    subtext: "Turn off for transparent floating lyrics"
                    checked: root.data.transparent_background === false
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
                    onToggled: root.backend.runAction("hotkeys", checked ? "enable" : "disable", {})
                }

                SectionHeader { text: "Saved snippet" }
                StyledTextField { id: snippetKey; Layout.fillWidth: true; placeholderText: "Key (A–Z, 0–9 or F1–F12)"; leadingIcon: "keyboard" }
                StyledTextField { id: snippetText; Layout.fillWidth: true; placeholderText: "Snippet text"; leadingIcon: "notes" }
                StyledTextField { id: snippetId; Layout.fillWidth: true; placeholderText: "Existing ID for edit/delete (optional)"; leadingIcon: "tag" }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    TextButton {
                        text: "Delete"
                        type: TextButton.Text
                        enabled: snippetId.text.length > 0
                        onClicked: root.backend.runAction("hotkeys", "snippet_delete", { id: snippetId.text })
                    }
                    TextButton {
                        text: "Save"
                        type: TextButton.Filled
                        enabled: snippetKey.text.length > 0 && snippetText.text.length > 0
                        onClicked: root.backend.runAction("hotkeys", "snippet_save", { key: snippetKey.text, text: snippetText.text, id: snippetId.text })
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
                dangerous: modelData.action === "sudo_reset" || modelData.action === "dns_rollback"
                onTriggered: {
                    if (modelData.action === "calibrate")
                        root.backend.runAction(root.moduleKey, modelData.action, {});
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
