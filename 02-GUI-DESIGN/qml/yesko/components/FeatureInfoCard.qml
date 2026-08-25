pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

ConnectedRect {
    id: root

    required property var card
    required property int cardIndex
    property bool editing: false
    property string draftTitle: ""
    property string draftSummary: ""
    property string draftSource: ""
    property string draftDetails: ""

    signal saveRequested(var value)

    function beginEdit(): void {
        root.draftTitle = String(root.card.title ?? "");
        root.draftSummary = String(root.card.summary ?? "");
        root.draftSource = String(root.card.folder ?? "");
        root.draftDetails = String(root.card.details ?? "");
        root.editing = true;
        titleField.forceActiveFocus();
    }

    function cancelEdit(): void {
        root.editing = false;
    }

    function saveEdit(): void {
        const value = {
            title: root.draftTitle.trim(),
            summary: root.draftSummary.trim(),
            folder: root.draftSource.trim(),
            details: root.draftDetails.trim(),
        };
        if (!value.title.length || !value.summary.length || !value.folder.length || !value.details.length)
            return;
        root.saveRequested(value);
        root.editing = false;
    }

    implicitHeight: body.implicitHeight + Tokens.padding.largeIncreased * 2

    ColumnLayout {
        id: body
        anchors.fill: parent
        anchors.margins: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            MaterialIcon {
                text: root.card.icon
                color: Colours.palette.m3primary
                fontStyle: Tokens.font.icon.large
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                StyledText {
                    visible: !root.editing
                    Layout.fillWidth: true
                    text: root.card.title
                    font: Tokens.font.body.large
                    elide: Text.ElideRight
                }

                StyledTextField {
                    id: titleField
                    visible: root.editing
                    Layout.fillWidth: true
                    text: root.draftTitle
                    placeholderText: "Feature title"
                    leadingIcon: "title"
                    Accessible.name: "Feature title"
                    onTextEdited: root.draftTitle = text
                }

                StyledText {
                    visible: !root.editing
                    Layout.fillWidth: true
                    text: root.card.summary
                    color: Colours.palette.m3onSurfaceVariant
                    font: Tokens.font.label.medium
                    wrapMode: Text.Wrap
                }

                StyledTextField {
                    id: summaryField
                    visible: root.editing
                    Layout.fillWidth: true
                    text: root.draftSummary
                    placeholderText: "Short description"
                    leadingIcon: "short_text"
                    Accessible.name: "Feature short description"
                    onTextEdited: root.draftSummary = text
                }
            }

            StyledText {
                visible: !root.editing
                text: root.card.folder
                color: Colours.palette.m3primary
                font: Tokens.font.label.small
                elide: Text.ElideRight
            }

            StyledTextField {
                id: sourceField
                visible: root.editing
                Layout.preferredWidth: 170
                text: root.draftSource
                placeholderText: "Folder / owner"
                leadingIcon: "folder"
                Accessible.name: "Feature source or folder"
                onTextEdited: root.draftSource = text
            }

            TextButton {
                visible: !root.editing
                text: "Edit"
                type: TextButton.Text
                Accessible.name: "Edit feature card"
                onClicked: root.beginEdit()
            }
        }

        StyledText {
            visible: !root.editing
            Layout.fillWidth: true
            text: root.card.details
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        ScrollView {
            visible: root.editing
            Layout.fillWidth: true
            implicitHeight: 120

            TextArea {
                id: detailsField
                width: parent.width
                text: root.draftDetails
                placeholderText: "Feature details"
                wrapMode: TextEdit.Wrap
                Accessible.name: "Feature details"
                onTextEdited: root.draftDetails = text
            }
        }

        RowLayout {
            visible: root.editing
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                text: "Saved locally"
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.label.small
            }

            TextButton {
                text: "Cancel"
                type: TextButton.Text
                onClicked: root.cancelEdit()
            }

            TextButton {
                text: "Save"
                type: TextButton.Filled
                enabled: root.draftTitle.trim().length > 0
                    && root.draftSummary.trim().length > 0
                    && root.draftSource.trim().length > 0
                    && root.draftDetails.trim().length > 0
                onClicked: root.saveEdit()
            }
        }
    }
}
