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
                    { label: "Charge to 100%", description: "Use manual 95–100% thresholds", icon: "battery_full", action: "full", privileged: true },
                    { label: "80% protection", description: "Restore the saved safe charge limit", icon: "battery_5_bar", action: "safe", privileged: true },
                    { label: "100% then 80%", description: "Arm automatic protection after reaching full", icon: "battery_charging_full", action: "auto", privileged: true },
                    { label: "Install auto-switch timer", description: "Install and enable the one-minute system timer", icon: "timer", action: "install_timer", privileged: true }
                ]
            }
        },
        Component {
            ModulePage {
                moduleKey: "network"
                pageTitle: "Network & Security"
                actions: [
                    { label: "Check DNS readiness", description: "Verify NextDNS and Quad9 DNS-over-TLS", icon: "fact_check", action: "dns_check" },
                    { label: "Enable managed DNS", description: "Enable the NextDNS + Quad9 DoT policy", icon: "dns", action: "dns_on", privileged: true },
                    { label: "Disable managed DNS", description: "Remove the managed resolver drop-in", icon: "dns", action: "dns_off", privileged: true },
                    { label: "Rollback DNS", description: "Restore the resolver state before the last change", icon: "undo", action: "dns_rollback", privileged: true },
                    { label: "Sudo timeout · 5 min", description: "Set the managed cache timeout", icon: "schedule", action: "sudo_5", privileged: true },
                    { label: "Sudo timeout · 15 min", description: "Set the managed cache timeout", icon: "schedule", action: "sudo_15", privileged: true },
                    { label: "Sudo timeout · 30 min", description: "Set the managed cache timeout", icon: "schedule", action: "sudo_30", privileged: true },
                    { label: "Lock sudo now", description: "Invalidate the current authentication cache", icon: "lock", action: "sudo_lock" },
                    { label: "Reset sudo policy", description: "Return to the system default timeout", icon: "settings_backup_restore", action: "sudo_reset", privileged: true }
                ]
            }
        },
        Component { UpdatesPage {} },
        Component { ToolsPage {} },
        Component { HealthPage {} }
    ]
}
