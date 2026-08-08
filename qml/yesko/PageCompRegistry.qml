pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.yesko.pages
import qs.modules.yesko.components

QtObject {
    readonly property list<Component> pages: [
        Component { OverviewPage {} },
        Component {
            SettingsStack {
                Component { InputPage {} }
                Component { HotkeyDetailPage {} }
            }
        },
        Component { MediaPage {} },
        Component {
            ModulePage {
                moduleKey: "battery"
                pageTitle: "Power"
                actions: [
                    { label: "Safe 80%", buttonText: "Choose Safe 80%", description: "Protect the battery with the saved safe limit", icon: "battery_5_bar", action: "safe", privileged: true, dangerous: true, confirmTitle: "Restore 80% protection", confirmText: "The saved safe charging thresholds will be restored.", confirmImpact: "Battery threshold files.", confirmRollback: "You can return to 100% mode from this page." },
                    { label: "Full 100%", buttonText: "Choose Full 100%", description: "Allow charging to the full battery limit", icon: "battery_full", action: "full", privileged: true, dangerous: true, confirmTitle: "Change battery limit", confirmText: "The charging thresholds will change to 95–100%.", confirmImpact: "Battery threshold files and the current charge policy.", confirmRollback: "The saved safe limit remains available through 80% protection." },
                    { label: "Auto 100 → 80", buttonText: "Choose Auto mode", description: "Reach full, then return to safe protection", icon: "battery_charging_full", action: "auto", privileged: true, dangerous: true, confirmTitle: "Enable automatic battery protection", confirmText: "The battery will allow 100% charging, then return to 80% protection.", confirmImpact: "Battery thresholds and the auto-switch setting.", confirmRollback: "Disable auto mode or restore the saved safe limit." },
                    { label: "Install auto-switch timer", buttonText: "Install timer", description: "Install the battery protection timer", icon: "timer", action: "install_timer", privileged: true, dangerous: true, confirmTitle: "Install battery timer", confirmText: "A user/system timer will monitor the battery and switch back to protection.", confirmImpact: "Systemd timer and service files.", confirmRollback: "The timer can be disabled or removed from the battery project." }
                ]
            }
        },
        Component {
            ModulePage {
                moduleKey: "network"
                pageTitle: "Network & Security"
                actions: [
                    { label: "Test DNS", buttonText: "Test DNS", description: "Check whether managed DNS is working", icon: "fact_check", action: "dns_check" },
                    { label: "Enable managed DNS", buttonText: "Enable managed DNS", description: "Use the protected managed DNS service", icon: "dns", action: "dns_on", privileged: true, dangerous: true, confirmTitle: "Enable managed DNS", confirmText: "Your password is required to enable managed DNS. The managed resolver policy will be installed.", confirmImpact: "DNS settings and the resolver service.", confirmRollback: "The previous DNS setting is saved and can be restored." },
                    { label: "Disable managed DNS", buttonText: "Disable managed DNS", description: "Return to the normal system DNS setting", icon: "dns", action: "dns_off", privileged: true, dangerous: true, confirmTitle: "Disable managed DNS", confirmText: "The managed resolver policy will be removed.", confirmImpact: "DNS settings and the resolver service.", confirmRollback: "The previous managed setting is saved for DNS rollback." },
                    { label: "Rollback DNS", buttonText: "Restore previous DNS", description: "Restore the previous DNS setting", icon: "undo", action: "dns_rollback", privileged: true, dangerous: true, confirmTitle: "Rollback DNS configuration", confirmText: "The last saved resolver configuration will be restored.", confirmImpact: "The managed DNS setting.", confirmRollback: "The current state is saved before restoring the previous setting." }
                ]
            }
        },
        Component { UpdatesPage {} },
        Component { ToolsPage {} },
        Component { SyncthingPage {} },
        Component { OtherPage {} },
        Component { BackupPage {} },
    ]
}
