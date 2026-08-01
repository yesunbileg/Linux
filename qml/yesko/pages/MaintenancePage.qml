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
    title: "Maintenance"
    readonly property var data: backend.moduleData("updates")
    readonly property var stages: ["Idle", "Checking", "Backup", "Updating", "Restoring", "Verifying", "Success", "Error"]
    readonly property string shownStage: backend.busy ? (backend.taskStage || "Checking") : (backend.taskState === "success" ? "Success" : backend.taskState === "error" ? "Error" : "Idle")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        StyledRect {
            Layout.fillWidth: true; implicitHeight: 230; radius: Tokens.rounding.extraLarge; color: shownStage === "Error" ? Colours.palette.m3errorContainer : shownStage === "Success" ? Colours.palette.m3primaryContainer : Colours.palette.m3surfaceContainerHigh
            ColumnLayout {
                anchors.centerIn: parent
                spacing: Tokens.spacing.small
                MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: shownStage === "Error" ? "error" : shownStage === "Success" ? "check_circle" : "system_update"; color: shownStage === "Error" ? Colours.palette.m3error : Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge }
                StyledText { Layout.alignment: Qt.AlignHCenter; text: shownStage; font: Tokens.font.title.large }
                StyledText { Layout.alignment: Qt.AlignHCenter; text: backend.operationProgress >= 0 && backend.progressReliable ? Math.round(backend.operationProgress) + "%" : (backend.taskStepTotal > 0 ? "Step " + backend.taskStep + " / " + backend.taskStepTotal : "Ready"); color: Colours.palette.m3onSurfaceVariant }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            TextButton { text: "Check compatibility"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: backend.runUpdateOperation("check") }
            TextButton { text: "Update"; type: TextButton.Filled; enabled: !backend.busy && data.compatibility?.ok !== false; onClicked: backend.requestConfirmation("updates", "run", {}, true, "Run Caelestia update", "A safety backup is created automatically before updating.", "Caelestia packages and YESKO integration.", "Restore the safety snapshot from Backup & Recovery.", true) }
            TextButton { text: "Diagnostics"; type: TextButton.Text; enabled: !backend.busy; onClicked: backend.runTask("health", "full", {}) }
        }
        StyledText { Layout.fillWidth: true; visible: backend.taskState === "error"; text: "Maintenance did not complete. Review the message, then open technical details if needed."; color: Colours.palette.m3error; wrapMode: Text.Wrap }
        OutputCard { backend: backend; moduleName: "updates" }
    }
    Component.onCompleted: backend.refreshStatus("updates")
}
