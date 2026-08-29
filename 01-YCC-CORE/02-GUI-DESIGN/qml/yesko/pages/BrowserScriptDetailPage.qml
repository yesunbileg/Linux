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
import qs.services

PageBase {
    id: root

    required property var backend
    required property string scriptKey
    property var card: BrowserScriptCatalog.defaultFor(root.scriptKey)
    property string draftTitle: ""
    property string draftTrigger: ""
    property string draftSummary: ""
    property string draftDetails: ""
    property string initialTitle: ""
    property string initialTrigger: ""
    property string initialSummary: ""
    property string initialDetails: ""
    property bool loaded: false
    property bool discardPromptVisible: false
    property string saveError: ""
    readonly property bool dirty: root.draftTitle !== root.initialTitle
        || root.draftTrigger !== root.initialTrigger
        || root.draftSummary !== root.initialSummary
        || root.draftDetails !== root.initialDetails
    readonly property bool valid: root.draftTitle.trim().length > 0
        && root.draftTrigger.trim().length > 0
        && root.draftSummary.trim().length > 0
        && root.draftDetails.trim().length > 0

    title: root.draftTitle.length ? root.draftTitle : root.card.title
    isSubPage: true

    function load(raw: string): void {
        const cards = BrowserScriptCatalog.normalized(raw ? JSON.parse(raw) : []);
        const found = cards.find(value => value.key === root.scriptKey) ?? BrowserScriptCatalog.defaultFor(root.scriptKey);
        root.card = found;
        root.draftTitle = String(found.title ?? "");
        root.draftTrigger = String(found.trigger ?? "");
        root.draftSummary = String(found.summary ?? "");
        root.draftDetails = String(found.details ?? "");
        root.initialTitle = root.draftTitle;
        root.initialTrigger = root.draftTrigger;
        root.initialSummary = root.draftSummary;
        root.initialDetails = root.draftDetails;
        root.loaded = true;
        root.saveError = "";
    }

    function loadSafely(raw: string): void {
        try {
            root.load(raw);
        } catch (error) {
            root.load("[]");
            root.saveError = "Saved Browser Scripts text could not be read; defaults are shown.";
        }
    }

    function requestBack(): void {
        if (root.dirty)
            root.discardPromptVisible = true;
        else
            root.nState.closeSubPage();
    }

    function saveScript(): void {
        if (!root.loaded || !root.valid)
            return;
        let current = [];
        try {
            current = BrowserScriptCatalog.normalized(scriptsFile.loaded ? JSON.parse(scriptsFile.text()) : []);
        } catch (error) {
            current = BrowserScriptCatalog.defaults.slice();
        }
        const next = current.map(value => value.key === root.scriptKey ? ({
            key: value.key,
            icon: value.icon,
            title: root.draftTitle.trim(),
            trigger: root.draftTrigger.trim(),
            summary: root.draftSummary.trim(),
            details: root.draftDetails.trim(),
            fileName: value.fileName,
        }) : value);
        root.saveError = "";
        scriptsFile.setText(JSON.stringify({ version: 1, scripts: next }, null, 2) + "\n");
        root.nState.closeSubPage();
    }

    Keys.onEscapePressed: event => {
        root.requestBack();
        event.accepted = true;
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
                id: scriptsFile
                path: BrowserScriptCatalog.dataPath
                preload: true
                atomicWrites: true
                blockWrites: true
                printErrors: false
                onLoaded: root.loadSafely(text())
                onLoadFailed: root.loadSafely("[]")
                onSaveFailed: root.saveError = "Browser Scripts text could not be saved."
            }
        }

        SectionHeader { first: true; text: "Script information" }

        ConnectedRect {
            first: true
            Layout.fillWidth: true
            implicitHeight: titleLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: titleLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small
                StyledText { text: "Title"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftTitle
                    leadingIcon: root.card.icon
                    Accessible.name: "Browser script title"
                    onTextEdited: root.draftTitle = text
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: triggerLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: triggerLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small
                StyledText { text: "Trigger"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftTrigger
                    leadingIcon: "keyboard"
                    Accessible.name: "Browser script trigger"
                    onTextEdited: root.draftTrigger = text
                }
            }
        }

        ConnectedRect {
            Layout.fillWidth: true
            implicitHeight: summaryLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: summaryLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small
                StyledText { text: "Summary"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                StyledTextField {
                    Layout.fillWidth: true
                    text: root.draftSummary
                    leadingIcon: "short_text"
                    Accessible.name: "Browser script summary"
                    onTextEdited: root.draftSummary = text
                }
            }
        }

        ConnectedRect {
            last: true
            Layout.fillWidth: true
            implicitHeight: detailsLayout.implicitHeight + Tokens.padding.largeIncreased * 2
            ColumnLayout {
                id: detailsLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small
                StyledText { text: "Details"; font: Tokens.font.label.medium; color: Colours.palette.m3onSurfaceVariant }
                TextArea {
                    Layout.fillWidth: true
                    implicitHeight: Math.max(140, contentHeight + Tokens.padding.medium)
                    text: root.draftDetails
                    placeholderText: "What this userscript does"
                    wrapMode: TextEdit.Wrap
                    Accessible.name: "Browser script details"
                    onTextEdited: root.draftDetails = text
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

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            Item { Layout.fillWidth: true }
            TextButton { text: "Cancel"; type: TextButton.Text; onClicked: root.requestBack() }
            TextButton {
                text: "Save changes"
                type: TextButton.Filled
                enabled: root.loaded && root.valid && root.dirty
                onClicked: root.saveScript()
            }
        }

        ConnectedRect {
            visible: root.discardPromptVisible
            Layout.fillWidth: true
            implicitHeight: discardRow.implicitHeight + Tokens.padding.medium * 2
            RowLayout {
                id: discardRow
                anchors.fill: parent
                anchors.margins: Tokens.padding.medium
                StyledText { Layout.fillWidth: true; text: "Discard unsaved changes?"; color: Colours.palette.m3onSurfaceVariant }
                TextButton { text: "Keep editing"; type: TextButton.Text; onClicked: root.discardPromptVisible = false }
                TextButton { text: "Discard"; type: TextButton.Tonal; onClicked: root.nState.closeSubPage() }
            }
        }
    }

    Component.onCompleted: {
        if (scriptsFile.loaded && scriptsFile.text().length)
            root.loadSafely(scriptsFile.text());
        else if (!root.loaded)
            root.loadSafely("[]");
    }
}
