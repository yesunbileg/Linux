pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services
import qs.modules.nexus.common
import qs.modules.yesko.components
import Quickshell
import Quickshell.Io

PageBase {
    id: root

    required property var backend

    title: "Anime English"
    isSubPage: false

    function localPath(url: var): string {
        let value = String(url ?? "");

        if (value.startsWith("file://"))
            value = value.slice(7);

        try {
            return decodeURIComponent(value);
        } catch (error) {
            return value;
        }
    }

    function fileName(path: string): string {
        const parts = String(path ?? "").split("/");
        return parts.length ? parts[parts.length - 1] : "";
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        Item {
            visible: false
            Layout.preferredWidth: 0
            Layout.preferredHeight: 0

            Process {
                id: learningPicker

                command: [
                    Quickshell.env("HOME")
                        + "/.local/libexec/yesko-control/anime-learning-file-picker",
                    "--learning"
                ]

                stdout: StdioCollector {
                    onStreamFinished: {
                        const selectedPath = this.text.trim();

                        if (selectedPath.length > 0)
                            AnimeEnglish.setLearningFile(selectedPath);
                    }
                }
            }

            Process {
                id: subtitlePicker

                command: [
                    Quickshell.env("HOME")
                        + "/.local/libexec/yesko-control/anime-learning-file-picker",
                    "--srt"
                ]

                stdout: StdioCollector {
                    onStreamFinished: {
                        const selectedPath = this.text.trim();

                        if (selectedPath.length > 0)
                            AnimeEnglish.setSubtitleFile(selectedPath);
                    }
                }
            }
        }

        SectionHeader {
            first: true
            text: "Anime English"
        }

        StableToggleRow {
            first: true
            last: true

            text: "Anime English"
            subtext: AnimeEnglish.enabled ? "On" : "Off"
            checked: AnimeEnglish.enabled

            onToggled: value => {
                if (value)
                    AnimeEnglish.show();
                else
                    AnimeEnglish.hide();
            }
        }

        SectionHeader {
            text: "Ctrl + Alt + E"
        }

        ConnectedRect {
            first: true
            last: false

            Layout.fillWidth: true

            implicitHeight:
                altEStatusContent.implicitHeight
                + Tokens.padding.medium * 2

            RowLayout {
                id: altEStatusContent

                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.largeIncreased

                spacing: Tokens.spacing.medium

                MaterialIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "keyboard"

                    color:
                        AnimeEnglish.enabled
                        && AnimeEnglish.overlayVisible
                            ? Colours.palette.m3primary
                            : Colours.palette.m3onSurfaceVariant

                    fontStyle: Tokens.font.icon.medium
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 0

                    StyledText {
                        Layout.fillWidth: true
                        text: "Ctrl + Alt + E"
                        font: Tokens.font.body.small
                    }

                    StyledText {
                        Layout.fillWidth: true
                        text: "Show or hide Anime English overlay"
                        color: Colours.palette.m3outline
                        font: Tokens.font.label.small
                        elide: Text.ElideRight
                    }
                }

                StyledRect {
                    Layout.alignment: Qt.AlignVCenter

                    implicitWidth:
                        altEStatusText.implicitWidth
                        + Tokens.padding.medium * 2

                    implicitHeight:
                        altEStatusText.implicitHeight
                        + Tokens.padding.extraSmall * 2

                    radius: Tokens.rounding.full
                    color: Colours.palette.m3surfaceContainerHighest

                    border.width:
                        AnimeEnglish.enabled
                        && AnimeEnglish.overlayVisible
                            ? 1
                            : 0

                    border.color: Colours.palette.m3primary

                    StyledText {
                        id: altEStatusText
                        anchors.centerIn: parent

                        text:
                            !AnimeEnglish.enabled
                                ? "Off"
                                : (
                                    AnimeEnglish.overlayVisible
                                        ? "Visible"
                                        : "Hidden"
                                )

                        color:
                            AnimeEnglish.enabled
                            && AnimeEnglish.overlayVisible
                                ? Colours.palette.m3primary
                                : Colours.palette.m3onSurfaceVariant

                        font: Tokens.font.label.small
                    }
                }
            }
        }

        StableToggleRow {
            first: false
            last: true

            text: "Pause video with overlay"

            subtext:
                AnimeEnglish.pauseWithOverlay
                    ? "Pause when shown • Resume when hidden"
                    : "Video keeps playing"

            checked: AnimeEnglish.pauseWithOverlay

            onToggled: value =>
                AnimeEnglish.setPauseWithOverlay(value)
        }

        SectionHeader {
            text: "Learning resources"
        }

        ActionRow {
            first: true
            last: false

            label: "Learning file"

            description:
                (root.fileName(AnimeEnglish.learningFile)
                    || "No file selected")
                + (AnimeEnglish.sourceMode === "learning" ? " • Active" : "")

            icon: "folder_open"
            buttonText: "Change"

            onTriggered: {
                if (!learningPicker.running)
                    learningPicker.running = true;
            }
        }

        ActionRow {
            first: false
            last: false

            label: "Subtitle file (.srt)"

            description:
                (root.fileName(AnimeEnglish.subtitleFile)
                    || "No SRT selected")
                + (AnimeEnglish.sourceMode === "srt" ? " • Active" : "")

            icon: "subtitles"
            buttonText: "Change"

            onTriggered: {
                if (!subtitlePicker.running)
                    subtitlePicker.running = true;
            }
        }

        ActionRow {
            first: false
            last: true

            label: "Ready-to-view JSON prompt"

            description:
                promptCopyTimer.running
                    ? "Copied to clipboard"
                    : "Copy prompt for generating learning JSON"

            icon:
                promptCopyTimer.running
                    ? "check_circle"
                    : "description"

            buttonText:
                promptCopyTimer.running
                    ? "Copied"
                    : "Copy"

            onTriggered: {
                const prompt = learningPromptView.text();

                if (prompt.length > 0) {
                    Quickshell.clipboardText = prompt;
                    promptCopyTimer.restart();
                }
            }
        }

        FileView {
            id: learningPromptView

            path: Quickshell.env("HOME")
                + "/YESKO-CONTROL-CENTER/08-ANIME-ENGLISH/config/ready-to-view-json-prompt.txt"
        }

        Timer {
            id: promptCopyTimer
            interval: 1800
        }
    }
}
