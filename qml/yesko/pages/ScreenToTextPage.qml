import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root

    required property var backend
    title: "Screen to Text"
    readonly property var tools: backend.moduleData("tools")
    readonly property bool available: tools.tools?.screen_to_text === true
    readonly property var installedLanguages: tools.tools?.screen_to_text_languages ?? []
    readonly property var languageChoices: [
        { id: "eng", label: "English" },
        { id: "mon", label: "Mongolian" },
        { id: "jpn", label: "Japanese" },
        { id: "deu", label: "German" },
        { id: "fra", label: "French" },
        { id: "rus", label: "Russian" },
        { id: "spa", label: "Spanish" },
        { id: "chi_sim", label: "Chinese (simplified)" }
    ]

    function selectedLanguages(): var {
        const selected = String(preferences.languages || "eng+mon").split("+").filter(value => value.length > 0);
        return selected.length ? selected : ["eng", "mon"];
    }

    function toggleLanguage(language: string): void {
        const next = selectedLanguages();
        const index = next.indexOf(language);
        if (index >= 0) {
            if (next.length === 1)
                return;
            next.splice(index, 1);
        } else if (installedLanguages.indexOf(language) >= 0) {
            next.push(language);
        }
        preferences.languages = next.join("+");
    }

    function installLanguage(language: string): void {
        backend.runAction("tools", "install_screen_text_language", { language: language });
    }

    function pageActivated(): void { backend.refreshStatus("tools"); }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        PersistentProperties {
            id: preferences
            property string languages: "eng+mon"
            reloadableId: "yesko-screen-to-text"
        }

        SectionHeader { first: true; text: "Screen to Text" }
        InfoRow {
            first: true
            last: true
            label: root.available ? "Ready" : "Unavailable"
            subtext: root.available ? "Select a region and copy recognized text" : "Install screen-to-text to use OCR"
            icon: root.available ? "check_circle" : "warning"
            iconColour: root.available ? Colours.palette.m3primary : Colours.palette.m3error
            value: root.available ? root.selectedLanguages().join(" + ") : "Unavailable"
        }
        SectionHeader { text: "OCR languages" }
        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: languageColumn.implicitHeight + Tokens.padding.medium * 2
            ColumnLayout {
                id: languageColumn
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                spacing: Tokens.spacing.extraSmall
                Repeater {
                    model: root.languageChoices
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        CheckBox {
                            Layout.fillWidth: true
                            text: modelData.label
                            checked: root.selectedLanguages().indexOf(modelData.id) >= 0
                            enabled: root.installedLanguages.indexOf(modelData.id) >= 0 && !root.backend.busy
                            onToggled: root.toggleLanguage(modelData.id)
                        }
                        StyledText {
                            visible: root.installedLanguages.indexOf(modelData.id) >= 0
                            text: "Installed"
                            color: Colours.palette.m3primary
                            font: Tokens.font.label.small
                        }
                        TextButton {
                            visible: root.installedLanguages.indexOf(modelData.id) < 0
                            text: "Install"
                            type: TextButton.Tonal
                            enabled: !root.backend.busy && root.tools.tools?.pacman === true
                            onClicked: root.installLanguage(modelData.id)
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    text: "Selected: " + root.selectedLanguages().join(" + ")
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.small
                }
            }
        }
        ActionRow {
            visible: root.available
            first: true
            last: true
            label: "Capture selected area"
            description: "Recognize English and Mongolian text and copy it"
            icon: "text_snippet"
            buttonText: "Select area"
            primary: true
            actionEnabled: !root.backend.busy
            onTriggered: root.backend.runAction("tools", "screen_to_text", { languages: root.selectedLanguages().join("+") })
        }
        OutputCard { backend: root.backend; moduleName: "tools"; successText: "Screen to Text capture started" }
    }

    Component.onCompleted: pageActivated()
}
