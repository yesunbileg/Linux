import QtQuick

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
