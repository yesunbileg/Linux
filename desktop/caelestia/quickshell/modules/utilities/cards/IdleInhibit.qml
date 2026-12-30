import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as Controls
import Quickshell.Io
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root

    property int minutes: 60
    property string timerStatus: ""
    property double deadline: 0
    property int remaining: 0
    property int pendingMinutes: 0
    function startTimer(m) {
        minutes = m;
        pendingMinutes = 0;
        IdleInhibitor.startTimer(m);
    }
    function tick() {
        remaining = Math.max(0, Math.ceil((deadline - Date.now()) / 1000));
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.visible && IdleInhibitor.enabled && root.remaining > 0
        onTriggered: root.tick()
    }
    readonly property real nonAnimHeight: layout.implicitHeight + (IdleInhibitor.enabled ? activeChip.implicitHeight + activeChip.anchors.topMargin : 0) + Tokens.padding.extraLargeIncreased + (IdleInhibitor.enabled ? timerPanel.implicitHeight + Tokens.spacing.medium : 0)

    implicitHeight: nonAnimHeight

    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer
    clip: true

    RowLayout {
        id: layout

        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        StyledRect {
            implicitWidth: implicitHeight
            implicitHeight: icon.implicitHeight + Tokens.padding.large

            radius: Tokens.rounding.full
            color: IdleInhibitor.enabled ? Colours.palette.m3secondary : Colours.palette.m3secondaryContainer

            MaterialIcon {
                id: icon

                anchors.centerIn: parent
                text: "coffee"
                color: IdleInhibitor.enabled ? Colours.palette.m3onSecondary : Colours.palette.m3onSecondaryContainer
                fontStyle: Tokens.font.icon.large
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            StyledText {
                Layout.fillWidth: true
                text: Tr.trCtx("Keep awake", "idle inhibitor")
                font: Tokens.font.body.medium
                elide: Text.ElideRight
            }

            StyledText {
                Layout.fillWidth: true
                text: IdleInhibitor.enabled ? Tr.trCtx("Preventing sleep mode", "idle inhibitor") : Tr.trCtx("Normal power management", "idle inhibitor")
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
                elide: Text.ElideRight
            }
        }

        StyledSwitch {
            checked: IdleInhibitor.enabled
            onToggled: IdleInhibitor.enabled = checked
        }
    }

    Loader {
        id: activeChip

        asynchronous: true
        anchors.bottom: IdleInhibitor.enabled ? timerPanel.top : parent.bottom
        anchors.left: parent.left
        anchors.topMargin: Tokens.spacing.large
        anchors.bottomMargin: IdleInhibitor.enabled ? Tokens.padding.large : -implicitHeight
        anchors.leftMargin: Tokens.padding.large

        opacity: IdleInhibitor.enabled ? 1 : 0
        scale: IdleInhibitor.enabled ? 1 : 0.5

        Component.onCompleted: active = Qt.binding(() => opacity > 0)

        sourceComponent: StyledRect {
            implicitWidth: activeText.implicitWidth + Tokens.padding.medium * 2
            implicitHeight: activeText.implicitHeight + Tokens.padding.small

            radius: Tokens.rounding.full
            color: Colours.palette.m3primary

            StyledText {
                id: activeText

                anchors.centerIn: parent
                // TRANSLATORS: %1 = a clock time, e.g. 14:30
                text: Tr.tr("Active since %1").arg(Qt.formatTime(IdleInhibitor.enabledSince, Units.twelveHourClock ? "hh:mm a" : "hh:mm"))
                color: Colours.palette.m3onPrimary
                font: Tokens.font.body.builders.small.size(Math.round(Tokens.font.body.small.pointSize * 0.9)).build()
            }
        }

        Behavior on anchors.bottomMargin {
            Anim {}
        }

        Behavior on opacity {
            Anim {
                type: Anim.StandardSmall
            }
        }

        Behavior on scale {
            Anim {}
        }
    }

    Process {
        id: timerCheck
        command: ["python", "-c", "import subprocess,time,re; s=subprocess.run(['systemctl','--user','show','yesko-keep-awake-sleep.timer','-p','ActiveState','-p','NextElapseUSecMonotonic'],capture_output=True,text=True).stdout; v=dict(x.split('=',1) for x in s.splitlines() if '=' in x); units={'h':3600,'min':60,'s':1,'ms':.001,'us':.000001}; t=sum(float(n)*units[u] for n,u in re.findall(r'([0-9.]+)(min|ms|us|h|s)',v.get('NextElapseUSecMonotonic',''))); print(int((time.time()+max(0,t-time.monotonic()))*1000) if v.get('ActiveState')=='active' and t else 0)"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.deadline = Number(text.trim()) || 0;
                root.tick();
            }
        }
    }
    Connections {
        target: IdleInhibitor
        function onEnabledChanged() {
            if (IdleInhibitor.enabled)
                timerCheck.running = true;
            else {
                root.deadline = 0;
                root.tick();
                root.pendingMinutes = 0;
            }
        }
        function onTimerChanged() {
            timerCheck.running = true;
        }
    }
    Component.onCompleted: if (IdleInhibitor.enabled)
        timerCheck.running = true
    ColumnLayout {
        id: timerPanel
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        visible: IdleInhibitor.enabled
        spacing: Tokens.spacing.medium
        RowLayout {
            Layout.fillWidth: true
            MaterialIcon {
                text: "timer"
            }
            StyledText {
                text: root.remaining > 0 ? "Sleep in" : "Sleep after"
                Layout.fillWidth: true
            }
            StyledText {
                text: root.remaining > 0 ? (root.remaining >= 3600 ? Math.floor(root.remaining / 3600) + "h " : "") + String(Math.floor(root.remaining / 60) % 60).padStart(2, "0") + ":" + String(root.remaining % 60).padStart(2, "0") : Math.floor(root.minutes / 60) + "h " + (root.minutes % 60) + "m"
                font: Tokens.font.title.large
                color: Colours.palette.m3primary
            }
        }
        StyledSlider {
            Layout.fillWidth: true
            Layout.preferredHeight: 24
            from: 0
            to: 480
            stepSize: 0
            interactionOnMove: root.remaining <= 0
            value: root.pendingMinutes > 0 ? root.pendingMinutes : root.remaining > 0 ? root.remaining / 60 : root.minutes
            onInteraction: v => {
                const m = Math.max(5, Math.min(480, Math.round(v * 96) * 5));
                if (root.remaining > 0)
                    root.pendingMinutes = m;
                else
                    root.minutes = m;
            }
        }
        RowLayout {
            Layout.fillWidth: true
            StyledText {
                text: "5 min"
                color: Colours.palette.m3onSurfaceVariant
            }
            Item {
                Layout.fillWidth: true
            }
            StyledText {
                text: "8 hours"
                color: Colours.palette.m3onSurfaceVariant
            }
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.pendingMinutes > 0
            text: "Are you sure? Set timer to " + root.pendingMinutes + " min?"
            wrapMode: Text.WordWrap
        }
        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: root.pendingMinutes > 0 ? ["Confirm", "Keep timer"] : [root.remaining > 0 ? "Restart timer" : "Start timer", "Cancel"]
                delegate: Controls.Button {
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: 44
                    enabled: !IdleInhibitor.busy
                    text: modelData
                    contentItem: StyledText {
                        text: parent.text
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        color: parent.modelData !== "Cancel" && parent.modelData !== "Keep timer" ? Colours.palette.m3onPrimary : Colours.palette.m3onSurface
                    }
                    background: StyledRect {
                        radius: Tokens.rounding.medium
                        color: parent.modelData !== "Cancel" && parent.modelData !== "Keep timer" ? Colours.palette.m3primary : Colours.palette.m3secondaryContainer
                        opacity: parent.enabled ? 1 : 0.45
                        border.width: parent.activeFocus || parent.hovered ? 1 : 0
                        border.color: Colours.palette.m3outline
                    }
                    onClicked: {
                        if (modelData === "Keep timer")
                            root.pendingMinutes = 0;
                        else if (modelData === "Confirm")
                            root.startTimer(root.pendingMinutes);
                        else if (modelData === "Restart timer")
                            root.pendingMinutes = root.minutes;
                        else if (modelData === "Start timer")
                            root.startTimer(root.minutes);
                        else {
                            IdleInhibitor.cancelTimer();
                        }
                    }
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: IdleInhibitor.timerStatus
            visible: text.length > 0
            color: Colours.palette.m3primary
            elide: Text.ElideRight
            font: Tokens.font.body.small
        }
    }

    Behavior on implicitHeight {
        Anim {}
    }
}
