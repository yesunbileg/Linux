import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.modules.yesko.components

PageBase {
    id: root
    required property var backend
    title: "Power"
    readonly property var data: backend.moduleData("battery")
    property int timerMinutes: 60
    property bool timerRunning: Boolean(data.temporary_full_active)
    property int remainingSeconds: Number(data.temporary_full_remaining_seconds ?? timerMinutes * 60)

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        StyledRect {
            Layout.fillWidth: true; Layout.fillHeight: true; implicitHeight: 300; radius: Tokens.rounding.extraLarge; color: Colours.palette.m3surfaceContainerHigh
            ColumnLayout { anchors.centerIn: parent; spacing: Tokens.spacing.small; MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: data.charging_state?.toLowerCase().includes("charg") ? "battery_charging_full" : "battery_full"; color: Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge }; StyledText { Layout.alignment: Qt.AlignHCenter; text: (data.capacity ?? "—") + "%"; font: Tokens.font.display.small }; StyledText { Layout.alignment: Qt.AlignHCenter; text: data.charging_state ?? "Battery status"; color: Colours.palette.m3onSurfaceVariant } }
            Row { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: Tokens.padding.large; spacing: Tokens.spacing.small; Repeater { model: ["Safe 80%", "Auto 100→80", "Full 100%"]; delegate: StyledRect { required property string modelData; width: 110; height: 30; radius: 15; color: data.mode === (index === 0 ? "safe" : index === 1 ? "auto" : "full") ? Colours.palette.m3primary : Colours.palette.m3surfaceContainerHighest; StyledText { anchors.centerIn: parent; text: modelData; font: Tokens.font.label.small }; StateLayer { anchors.fill: parent; onClicked: backend.requestConfirmation("battery", index === 0 ? "safe" : index === 1 ? "auto" : "full", {}, true, "Change battery mode", "The battery mode will change after confirmation.", "Battery threshold policy.", "Select a confirmed mode again.") } } } }
        }
        RowLayout { Layout.fillWidth: true; StyledText { text: timerRunning ? Qt.formatTime(new Date(remainingSeconds * 1000), "hh:mm") : "00:00"; font: Tokens.font.title.medium; Layout.fillWidth: true }; TextButton { text: timerRunning ? "pause" : "play_arrow"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: timerRunning ? backend.runAction("battery", "full_timer_cancel", {}) : backend.requestConfirmation("battery", "full_timer", { duration: timerMinutes }, true, "Start temporary Full 100%", "Full charging is enabled for the selected time, then Safe 80% returns.", "Battery threshold policy and a system timer.", "Pause or let the timer expire.") }; TextButton { text: "Edit timer"; type: TextButton.Text; enabled: !backend.busy; onClicked: timerMinutes = timerMinutes === 60 ? 120 : 60 } }
        OutputCard { backend: backend; moduleName: "battery" }
        Timer { id: countdown; interval: 1000; repeat: true; running: root.visible && root.timerRunning; onTriggered: { root.remainingSeconds = Math.max(0, root.remainingSeconds - 1); if (root.remainingSeconds === 0) { root.timerRunning = false; root.backend.runAction("battery", "full_timer_cancel", {}); root.backend.refreshStatus("battery") } } }
    }
    Component.onCompleted: backend.refreshStatus("battery")
}
