pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components
import qs.services

PageBase {
    id: root

    required property var backend
    title: "Insomnia"
    isSubPage: false

    readonly property var session: backend.moduleData("insomnia")
    readonly property bool sessionActive: session.active === true
    readonly property int secondsToAdd: Number(daysField.text || 0) * 86400
        + Number(hoursField.text || 0) * 3600 + Number(minutesField.text || 0) * 60
    readonly property bool durationValid: secondsToAdd >= 60
        && secondsToAdd <= (sessionActive ? Math.max(0, 604800 - secondsRemaining) : 604800)
    property bool pageVisible: false
    property bool expirationRefreshSent: false
    property int statusRefreshTicks: 0
    property real clockNow: Date.now() / 1000
    readonly property int secondsRemaining: sessionActive
        ? Math.max(0, Math.ceil(Number(session.ends_at) - clockNow)) : 0

    function pageActivated(): void {
        pageVisible = true;
        clockNow = Date.now() / 1000;
        backend.refreshStatus("insomnia");
    }

    function pageDeactivated(): void { pageVisible = false; }

    function submitDuration(): void {
        if (!durationValid || backend.busy)
            return;
        expirationRefreshSent = false;
        backend.runAction("insomnia", sessionActive ? "extend" : "start", { seconds: secondsToAdd });
    }

    function setPreset(minutes: int): void {
        daysField.text = "0";
        hoursField.text = String(Math.floor(minutes / 60));
        minutesField.text = String(minutes % 60);
    }

    function formatRemaining(total: int): string {
        const days = Math.floor(total / 86400);
        const hours = Math.floor((total % 86400) / 3600);
        const minutes = Math.floor((total % 3600) / 60);
        const seconds = total % 60;
        const clock = [hours, minutes, seconds].map(value => String(value).padStart(2, "0")).join(":");
        return days > 0 ? days + "d " + clock : clock;
    }

    ColumnLayout {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.top
        width: root.cappedWidth
        spacing: Tokens.spacing.extraSmall / 2

        SectionHeader { first: true; text: "Timed awake session" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: heroLayout.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: heroLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.medium

                    MaterialIcon {
                        text: "visibility"
                        color: root.sessionActive ? Colours.palette.m3primary : Colours.palette.m3onSurfaceVariant
                        fontStyle: Tokens.font.icon.extraLarge
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            text: root.sessionActive ? "Session active" : "Stay focused"
                            font: Tokens.font.title.small
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: root.sessionActive ? "Sleep, idle and lid handling are blocked until the timer ends" : "Choose how long to keep this computer awake, even with the lid closed"
                            color: Colours.palette.m3outline
                            font: Tokens.font.label.small
                            wrapMode: Text.WordWrap
                        }
                    }

                    Rectangle {
                        visible: root.sessionActive
                        radius: Tokens.rounding.full
                        color: Colours.palette.m3primaryContainer
                        implicitWidth: activeLabel.implicitWidth + Tokens.padding.medium
                        implicitHeight: activeLabel.implicitHeight + Tokens.padding.small
                        StyledText {
                            id: activeLabel
                            anchors.centerIn: parent
                            text: "ON"
                            color: Colours.palette.m3onPrimaryContainer
                            font: Tokens.font.label.medium
                        }
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.sessionActive
                    horizontalAlignment: Text.AlignHCenter
                    text: root.secondsRemaining > 0 ? root.formatRemaining(root.secondsRemaining) : "00:00:00"
                    color: Colours.palette.m3primary
                    font: Tokens.font.title.large
                    Accessible.name: "Time remaining: " + root.formatRemaining(root.secondsRemaining)
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.sessionActive
                    horizontalAlignment: Text.AlignHCenter
                    text: root.session.lid_actions_ready !== true
                        ? "Lid detection unavailable; the awake session is still active."
                        : root.session.lid_action_error
                        ? String(root.session.lid_action_error)
                        : root.session.lid_closed === true
                        ? "Lid closed: laptop display off and audio muted."
                        : "Lid open: display and audio are unchanged."
                    color: root.session.lid_actions_ready === true && !root.session.lid_action_error
                        ? Colours.palette.m3outline : Colours.palette.m3error
                    font: Tokens.font.label.small
                    wrapMode: Text.WordWrap
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.session.ok === false
                    text: String(root.session.error ?? root.session.technicalDetails ?? "Awake session status could not be read.")
                    color: Colours.palette.m3error
                    font: Tokens.font.label.small
                    wrapMode: Text.WordWrap
                }

            }
        }

        SectionHeader { text: root.sessionActive ? "Add time" : "Session length" }

        ConnectedRect {
            first: true
            last: true
            Layout.fillWidth: true
            implicitHeight: durationLayout.implicitHeight + Tokens.padding.largeIncreased * 2

            ColumnLayout {
                id: durationLayout
                anchors.fill: parent
                anchors.margins: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.medium

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall / 2
                        StyledText { text: "Days"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
                        StyledTextField {
                            id: daysField
                            Layout.fillWidth: true
                            text: "0"
                            maximumLength: 1
                            inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText
                            validator: IntValidator { bottom: 0; top: 7 }
                            Accessible.name: "Days to keep awake"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall / 2
                        StyledText { text: "Hours"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
                        StyledTextField {
                            id: hoursField
                            Layout.fillWidth: true
                            text: "1"
                            maximumLength: 2
                            inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText
                            validator: IntValidator { bottom: 0; top: 23 }
                            Accessible.name: "Hours to keep awake"
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall / 2
                        StyledText { text: "Minutes"; color: Colours.palette.m3outline; font: Tokens.font.label.small }
                        StyledTextField {
                            id: minutesField
                            Layout.fillWidth: true
                            text: "0"
                            maximumLength: 2
                            inputMethodHints: Qt.ImhDigitsOnly | Qt.ImhNoPredictiveText
                            validator: IntValidator { bottom: 0; top: 59 }
                            Accessible.name: "Minutes to keep awake"
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true
                    TextButton { text: "25 min"; type: TextButton.Text; onClicked: root.setPreset(25) }
                    TextButton { text: "1 hour"; type: TextButton.Text; onClicked: root.setPreset(60) }
                    TextButton { text: "2 hours"; type: TextButton.Text; onClicked: root.setPreset(120) }
                    Item { Layout.fillWidth: true }
                }

                StyledText {
                    Layout.fillWidth: true
                    visible: root.secondsToAdd > 0 && !root.durationValid
                    text: root.secondsToAdd < 60 ? "Choose at least 1 minute." : "A session can last up to 7 days total."
                    color: Colours.palette.m3error
                    font: Tokens.font.label.small
                    wrapMode: Text.WordWrap
                }

                RowLayout {
                    Layout.fillWidth: true
                    TextButton {
                        Layout.fillWidth: true
                        text: root.sessionActive ? "Add time" : "Start session"
                        type: TextButton.Filled
                        enabled: root.durationValid && root.session.ok !== false && !root.backend.busy
                        onClicked: root.submitDuration()
                    }
                    TextButton {
                        visible: root.sessionActive || root.session.ok === false
                        text: "End"
                        type: TextButton.Tonal
                        enabled: !root.backend.busy
                        onClicked: root.backend.runAction("insomnia", "end", ({}))
                    }
                }
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            text: "When the lid closes during a session, only the laptop display turns off and audio outputs mute. Apps keep running. Opening the lid or ending the session restores their previous states. Keep the laptop on a hard, ventilated surface, not in a bag."
            color: Colours.palette.m3outline
            font: Tokens.font.label.small
            wrapMode: Text.WordWrap
        }

        TextButton {
            Layout.alignment: Qt.AlignLeft
            text: "Original Insomnia project ↗"
            type: TextButton.Text
            onClicked: Qt.openUrlExternally("https://github.com/krishhgg/Insomnia")
        }

        OutputCard { backend: root.backend; moduleName: "insomnia" }

        Item {
            visible: false
            Layout.preferredWidth: 0
            Layout.minimumWidth: 0
            Layout.preferredHeight: 0
            Layout.minimumHeight: 0

            Timer {
                interval: 1000
                repeat: true
                running: root.pageVisible && root.sessionActive
                onTriggered: {
                    root.clockNow = Date.now() / 1000;
                    root.statusRefreshTicks += 1;
                    if (root.secondsRemaining === 0 && !root.expirationRefreshSent) {
                        root.statusRefreshTicks = 0;
                        root.expirationRefreshSent = true;
                        root.backend.refreshStatus("insomnia");
                    } else if (root.statusRefreshTicks >= 5) {
                        root.statusRefreshTicks = 0;
                        root.backend.refreshStatus("insomnia");
                    }
                }
            }
        }
    }

    Component.onCompleted: pageActivated()
}
