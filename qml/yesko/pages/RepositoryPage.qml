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
    title: "Commits"
    property string commitMessage: ""

    readonly property var data: backend.moduleData("repository")
    readonly property var commits: data.commits ?? []
    readonly property var changes: data.changes ?? []
    readonly property bool canCommit: root.commitMessage.trim().length > 0 && root.changes.length > 0 && !root.backend.busy

    function pageActivated(): void { backend.refreshStatus("repository"); }

    function friendlyDate(value: var): string {
        const date = new Date(String(value ?? ""));
        if (isNaN(date.getTime()))
            return "Unknown date";
        return date.toLocaleDateString(undefined, { year: "numeric", month: "short", day: "numeric" })
            + " · " + date.toLocaleTimeString(undefined, { hour: "2-digit", minute: "2-digit" });
    }

    function commit(): void {
        if (!canCommit)
            return;
        backend.runAction("repository", "commit", { message: root.commitMessage, push: "true" });
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "GitHub" }

        InfoRow {
            first: true
            last: true
            label: root.data.branch ?? "Repository"
            subtext: root.data.dirty === true
                ? root.changes.length + " uncommitted source change(s)"
                : (root.data.excluded_local_files?.length > 0
                    ? "Source tree is clean · local data stays on this machine"
                    : "Working tree is clean")
            icon: root.data.dirty === true ? "edit_note" : "check_circle"
            iconColour: root.data.dirty === true ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
            value: root.data.remote ?? "No origin remote"
        }

        SectionHeader { text: "Push changes" }

        StyledTextField {
            Layout.fillWidth: true
            placeholderText: "Change note"
            leadingIcon: "commit"
            text: root.commitMessage
            enabled: !root.backend.busy
            activeFocusOnTab: true
            Accessible.name: "Change note for GitHub"
            onTextEdited: root.commitMessage = text
            Keys.onReturnPressed: event => { root.commit(); event.accepted = true; }
        }

        RowLayout {
            Layout.fillWidth: true

            StyledText {
                Layout.fillWidth: true
                text: root.changes.length ? "Add a note, then upload your changes." : "No source changes are ready to upload."
                color: root.changes.length ? Colours.palette.m3onSurfaceVariant : Colours.palette.m3outline
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }

            TextButton {
                text: "Push to GitHub"
                type: TextButton.Filled
                enabled: root.canCommit
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: "Push changes to GitHub"
                onClicked: root.commit()
            }
        }

        SectionHeader { text: "Commit history" }

        StyledText {
            Layout.fillWidth: true
            visible: root.commits.length === 0
            text: "No commits found."
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.medium
        }

        ListView {
            id: history

            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.minimumHeight: 220
            clip: true
            spacing: Tokens.spacing.extraSmall
            model: root.commits
            reuseItems: true
            cacheBuffer: 240

            delegate: ConnectedRect {
                required property var modelData
                width: history.width
                implicitHeight: body.implicitHeight + Tokens.padding.medium * 2

                RowLayout {
                    id: body
                    anchors.fill: parent
                    anchors.margins: Tokens.padding.medium
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        text: "commit"
                        color: Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.medium
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        StyledText {
                            Layout.fillWidth: true
                            text: modelData.message
                            font: Tokens.font.body.small
                            elide: Text.ElideRight
                        }

                        StyledText {
                            Layout.fillWidth: true
                            text: modelData.short + " · " + root.friendlyDate(modelData.date)
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }

        OutputCard {
            backend: root.backend
            moduleName: "repository"
            successText: root.backend.lastResult?.pushed === true ? "Changes uploaded to GitHub" : "Changes saved locally"
            failureText: root.backend.lastResult?.commit ? "Changes saved locally, but GitHub upload failed" : "Changes could not be saved"
        }

        Connections {
            target: root.backend
            function onOperationFinished(): void {
                if (root.backend.lastResult?.module === "repository" && root.backend.lastResult?.ok === true)
                    root.commitMessage = "";
            }
        }
    }

    Component.onCompleted: pageActivated()
}
