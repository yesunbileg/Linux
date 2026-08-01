import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.components.controls
import qs.services

StyledRect {
    id: root
    required property var backend
    property string moduleName: ""
    property string ownerPage: ""
    property bool detailsVisible: false

    Layout.fillWidth: true
    readonly property string shownModule: backend.busy ? backend.operationModule : backend.lastOperationModule
    readonly property string shownOwner: backend.busy ? backend.operationOwnerPage : backend.lastOperationOwnerPage
    readonly property bool routeMatches: ownerPage.length ? shownOwner === ownerPage : (shownModule === moduleName || (moduleName === "media" && shownModule === "downloads") || (moduleName === "hotkeys" && shownModule === "touchpad") || moduleName === "overview")
    visible: routeMatches && (backend.output.length > 0 || backend.busy || backend.taskState !== "idle")
    color: Colours.tPalette.m3surfaceContainerHigh
    radius: Tokens.rounding.large
    implicitHeight: layout.implicitHeight + Tokens.padding.large * 2

    ColumnLayout {
        id: layout
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true

            LoadingIndicator {
                visible: root.backend.busy
                animated: visible
                implicitSize: 18
            }

            MaterialIcon {
                visible: !root.backend.busy
                text: root.backend.taskState === "error" ? "error" : root.backend.taskState === "cancelled" ? "cancel" : "check_circle"
                color: root.backend.taskState === "error" ? Colours.palette.m3error : Colours.palette.m3primary
                fontStyle: Tokens.font.icon.small
            }

            StyledText {
                Layout.fillWidth: true
                text: root.backend.busy ? "Working · " + (root.backend.operationStepCount > 0 ? "Step " + root.backend.operationStepIndex + " of " + root.backend.operationStepCount : root.backend.taskStage) : root.backend.taskState === "error" ? "Action failed" : root.backend.taskState === "success" ? "Done ✓" : root.backend.taskState
                font: Tokens.font.label.medium
            }

            TextButton {
                visible: root.backend.taskState === "loading"
                text: "Cancel"
                type: TextButton.Text
                onClicked: root.backend.cancelTask()
            }
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.backend.taskState === "error"
            text: root.backend.operationSummary.length ? root.backend.operationSummary : "The action did not complete. Review technical details, then try again."
            wrapMode: Text.Wrap
            color: Colours.palette.m3error
            font: Tokens.font.body.medium
        }

        TextButton {
            visible: root.backend.output.length > 0
            text: root.detailsVisible ? "Hide technical details" : "Show technical details"
            type: TextButton.Text
            onClicked: root.detailsVisible = !root.detailsVisible
        }

        StyledText {
            Layout.fillWidth: true
            visible: root.detailsVisible
            text: root.backend.output
            wrapMode: Text.WrapAnywhere
            color: Colours.palette.m3onSurfaceVariant
            font: Tokens.font.body.small
        }
    }
}
