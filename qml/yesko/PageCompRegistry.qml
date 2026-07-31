pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.modules.yesko.pages

QtObject {
    readonly property list<Component> pages: [
        Component { OverviewPage {} },
        Component {
            ModulePage {
                moduleKey: "hotkeys"
                pageTitle: "Hotkeys & Clipboard"
                actions: [
                    { label: "Regenerate bindings", description: "Rebuild and verify the Hyprland binding file", icon: "refresh", action: "regenerate" },
                    { label: "Probe live path", description: "Check focus and paste routing without pasting", icon: "troubleshoot", action: "probe" }
                ]
            }
        },
        Component {
            ModulePage {
                moduleKey: "touchpad"
                pageTitle: "Touchpad"
                actions: [
                    { label: "Calibrate Enter tap", description: "Open the five-tap calibration in a terminal", icon: "tune", action: "calibrate" }
                ]
            }
        },
        Component {
            ModulePage {
                moduleKey: "media"
                pageTitle: "Media & Lyrics"
                actions: [
                    { label: "Reset position and size", description: "Restore the default floating lyrics geometry", icon: "restart_alt", action: "reset" },
                    { label: "Open local library", description: "Inspect saved local lyrics", icon: "library_music", action: "library" }
                ]
            }
        },
        Component { DownloadsPage {} },
        Component {
            ModulePage {
                moduleKey: "battery"
                pageTitle: "Battery"
                actions: [
                    { label: "Charge to 100%", description: "Use manual 95–100% thresholds", icon: "battery_full", action: "full", privileged: true, dangerous: true, confirmTitle: "Change battery limit", confirmText: "The charging thresholds will change to 95–100%.", confirmImpact: "Battery threshold files and the current charge policy.", confirmRollback: "The saved safe limit remains available through 80% protection." },
                    { label: "80% protection", description: "Restore the saved safe charge limit", icon: "battery_5_bar", action: "safe", privileged: true, dangerous: true, confirmTitle: "Restore 80% protection", confirmText: "The saved safe charging thresholds will be restored.", confirmImpact: "Battery threshold files.", confirmRollback: "You can return to 100% mode from this page." },
                    { label: "100% then 80%", description: "Arm automatic protection after reaching full", icon: "battery_charging_full", action: "auto", privileged: true, dangerous: true, confirmTitle: "Enable automatic battery protection", confirmText: "The battery will allow 100% charging, then return to 80% protection.", confirmImpact: "Battery thresholds and the auto-switch setting.", confirmRollback: "Disable auto mode or restore the saved safe limit." },
                    { label: "Install auto-switch timer", description: "Install and enable the one-minute system timer", icon: "timer", action: "install_timer", privileged: true, dangerous: true, confirmTitle: "Install battery timer", confirmText: "A user/system timer will monitor the battery and switch back to protection.", confirmImpact: "Systemd timer and service files.", confirmRollback: "The timer can be disabled or removed from the battery project." }
                ]
            }
        },
        Component {
            ModulePage {
                moduleKey: "network"
                pageTitle: "Network & Security"
                actions: [
                    { label: "Check DNS readiness", description: "Verify NextDNS and Quad9 DNS-over-TLS", icon: "fact_check", action: "dns_check" },
                    { label: "Enable managed DNS", description: "Enable the NextDNS + Quad9 DoT policy", icon: "dns", action: "dns_on", privileged: true, dangerous: true, confirmTitle: "Enable managed DNS", confirmText: "systemd-resolved will use the managed NextDNS and Quad9 policy.", confirmImpact: "/etc/systemd/resolved.conf.d/70-nextdns-primary.conf and resolver restart.", confirmRollback: "The previous drop-in is snapshotted and DNS Rollback restores it." },
                    { label: "Disable managed DNS", description: "Remove the managed resolver drop-in", icon: "dns", action: "dns_off", privileged: true, dangerous: true, confirmTitle: "Disable managed DNS", confirmText: "The managed resolver drop-in will be removed.", confirmImpact: "systemd-resolved configuration and resolver restart.", confirmRollback: "The previous drop-in is snapshotted and DNS Rollback restores it." },
                    { label: "Rollback DNS", description: "Restore the resolver state before the last change", icon: "undo", action: "dns_rollback", privileged: true, dangerous: true, confirmTitle: "Rollback DNS configuration", confirmText: "The last saved resolver configuration will be restored.", confirmImpact: "The managed systemd-resolved drop-in.", confirmRollback: "The current state is not deleted until the next DNS snapshot." },
                    { label: "Sudo timeout · 5 min", description: "Set the managed cache timeout", icon: "schedule", action: "sudo_5", privileged: true, dangerous: true, confirmTitle: "Set sudo timeout", confirmText: "YESKO will set the current user's sudo cache timeout to 5 minutes.", confirmImpact: "/etc/sudoers.d/90-yesko-sudo-session.", confirmRollback: "Reset sudo policy removes the managed file." },
                    { label: "Sudo timeout · 15 min", description: "Set the managed cache timeout", icon: "schedule", action: "sudo_15", privileged: true, dangerous: true, confirmTitle: "Set sudo timeout", confirmText: "YESKO will set the current user's sudo cache timeout to 15 minutes.", confirmImpact: "/etc/sudoers.d/90-yesko-sudo-session.", confirmRollback: "Reset sudo policy removes the managed file." },
                    { label: "Sudo timeout · 30 min", description: "Set the managed cache timeout", icon: "schedule", action: "sudo_30", privileged: true, dangerous: true, confirmTitle: "Set sudo timeout", confirmText: "YESKO will set the current user's sudo cache timeout to 30 minutes.", confirmImpact: "/etc/sudoers.d/90-yesko-sudo-session.", confirmRollback: "Reset sudo policy removes the managed file." },
                    { label: "Lock sudo now", description: "Invalidate the current authentication cache", icon: "lock", action: "sudo_lock" },
                    { label: "Reset sudo policy", description: "Return to the system default timeout", icon: "settings_backup_restore", action: "sudo_reset", privileged: true, dangerous: true, confirmTitle: "Reset sudo policy", confirmText: "The YESKO-managed sudo timeout policy will be removed.", confirmImpact: "/etc/sudoers.d/90-yesko-sudo-session.", confirmRollback: "The system default sudo timeout will be used; the managed file is not recoverable from this action." }
                ]
            }
        },
        Component { UpdatesPage {} },
        Component { ToolsPage {} },
        Component { HealthPage {} }
    ]
}
