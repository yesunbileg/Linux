pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
    id: root

    property alias enabled: props.enabled
    readonly property alias enabledSince: props.enabledSince

    onEnabledChanged: {
        if (enabled)
            props.enabledSince = new Date();
        else
            cancelTimer();
    }

    property bool busy: timerCommand.running
    property string timerStatus: ""
    signal timerChanged
    property bool cancelPending: false
    function cancelTimer() {
        if (timerCommand.running) {
            cancelPending = true;
            return;
        }
        timerCommand.command = ["sh", "-c", "systemctl --user stop yesko-keep-awake-sleep.timer 2>/dev/null || ! systemctl --user is-active --quiet yesko-keep-awake-sleep.timer"];
        timerCommand.running = true;
    }
    function startTimer(m) {
        if (!enabled || busy || m < 5 || m > 480)
            return;
        timerCommand.command = ["sh", "-c", "systemctl --user stop yesko-keep-awake-sleep.timer 2>/dev/null; exec systemd-run --user --unit=yesko-keep-awake-sleep --on-active=" + Math.round(m) + "min /usr/bin/systemctl suspend"];
        timerCommand.running = true;
    }
    Component.onCompleted: if (!enabled)
        cancelTimer()
    Process {
        id: timerCommand
        onExited: (code, status) => {
            root.timerStatus = code === 0 ? "" : "Unable to update timer";
            if (root.cancelPending) {
                root.cancelPending = false;
                Qt.callLater(root.cancelTimer);
            }
            root.timerChanged();
        }
    }

    PersistentProperties {
        id: props

        property bool enabled
        property date enabledSince

        reloadableId: "idleInhibitor"
    }

    IdleInhibitor {
        enabled: props.enabled
        window: PanelWindow {
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            mask: Region {}
        }
    }

    IpcHandler {
        function isEnabled(): bool {
            return props.enabled;
        }

        function toggle(): void {
            props.enabled = !props.enabled;
        }

        function enable(): void {
            props.enabled = true;
        }

        function disable(): void {
            props.enabled = false;
        }

        target: "idleInhibitor"
    }
}
