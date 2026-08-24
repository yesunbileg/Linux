import QtQuick

ModulePage {
    moduleKey: "network"
    pageTitle: "DNS Protection"
    actions: [
        { label: "Test DNS", buttonText: "Test DNS", description: "Check whether managed DNS is working", icon: "fact_check", action: "dns_check" },
        { label: "Enable managed DNS", buttonText: "Enable managed DNS", description: "Use the protected managed DNS service", icon: "dns", action: "dns_on", privileged: true, dangerous: true, confirmTitle: "Enable managed DNS", confirmText: "Your password is required to enable managed DNS. The managed resolver policy will be installed.", confirmImpact: "DNS settings and the resolver service.", confirmRollback: "The previous DNS setting is saved and can be restored." },
        { label: "Disable managed DNS", buttonText: "Disable managed DNS", description: "Return to the normal system DNS setting", icon: "dns", action: "dns_off", privileged: true, dangerous: true, confirmTitle: "Disable managed DNS", confirmText: "The managed resolver policy will be removed.", confirmImpact: "DNS settings and the resolver service.", confirmRollback: "The previous managed setting is saved for DNS rollback." },
        { label: "Rollback DNS", buttonText: "Restore previous DNS", description: "Restore the previous DNS setting", icon: "undo", action: "dns_rollback", privileged: true, dangerous: true, confirmTitle: "Rollback DNS configuration", confirmText: "The last saved resolver configuration will be restored.", confirmImpact: "The managed DNS setting.", confirmRollback: "The current state is saved before restoring the previous setting." }
    ]
}
