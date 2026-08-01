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
    title: "Network & Security"
    readonly property var data: backend.moduleData("network")

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium
        StyledRect {
            Layout.fillWidth: true; Layout.fillHeight: true; implicitHeight: 270; radius: Tokens.rounding.extraLarge; color: data.dns?.healthy === false ? Colours.palette.m3errorContainer : Colours.palette.m3primaryContainer
            ColumnLayout { anchors.centerIn: parent; spacing: Tokens.spacing.small; MaterialIcon { Layout.alignment: Qt.AlignHCenter; text: data.dns?.healthy === false ? "error" : "dns"; color: data.dns?.healthy === false ? Colours.palette.m3error : Colours.palette.m3primary; fontStyle: Tokens.font.icon.extraLarge }; StyledText { Layout.alignment: Qt.AlignHCenter; text: data.dns?.provider ?? "DNS"; font: Tokens.font.title.large }; StyledText { Layout.alignment: Qt.AlignHCenter; text: data.dns?.summary ?? "Checking"; color: Colours.palette.m3onSurfaceVariant }; StyledText { Layout.alignment: Qt.AlignHCenter; text: data.dns?.managed ? "Managed" : "Standard"; color: Colours.palette.m3onSurfaceVariant } }
        }
        RowLayout { Layout.fillWidth: true; ToggleRow { Layout.fillWidth: true; text: "Managed DNS"; subtext: "Use the selected protected resolver"; checked: data.dns?.managed === true; enabled: !backend.busy; onToggled: backend.requestConfirmation("network", checked ? "dns_on" : "dns_off", {}, true, checked ? "Enable managed DNS" : "Disable managed DNS", checked ? "The managed resolver policy will be installed." : "The managed resolver policy will be removed.", "DNS settings and resolver service.", "Use DNS rollback to restore the previous setting.") }; ToggleRow { Layout.fillWidth: true; text: "Fallback"; subtext: "Return to standard DNS on failure"; checked: data.dns?.auto_fallback === true; enabled: !backend.busy; onToggled: backend.runAction("network", checked ? "dns_fallback_on" : "dns_fallback_off", {}) } }
        RowLayout { Layout.fillWidth: true; TextButton { text: "Test DNS"; type: TextButton.Tonal; enabled: !backend.busy; onClicked: backend.runAction("network", "dns_check", {}) }; TextButton { text: "Rollback DNS"; type: TextButton.Text; enabled: !backend.busy && data.dns?.rollback_available === true; onClicked: backend.requestConfirmation("network", "dns_rollback", {}, true, "Rollback DNS", "Restore the previous resolver configuration.", "Managed DNS and fallback settings.", "The current state is saved before restoring.") } }
        OutputCard { backend: backend; moduleName: "network" }
    }
    Component.onCompleted: backend.refreshStatus("network")
}
