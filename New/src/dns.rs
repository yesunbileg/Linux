//! Private NextDNS over TLS through one systemd-resolved drop-in.

use std::fs;
use std::path::Path;

use crate::util::{Context, Result, atomic_write, run};

pub const DROPIN: &str = "/etc/systemd/resolved.conf.d/70-nextdns-primary.conf";
pub const POLICY: &str = "[Resolve]\nDNS=45.90.28.0#2d4d39.dns1.nextdns.io\nFallbackDNS=\nDomains=~.\nDNSSEC=no\nDNSOverTLS=yes\nCache=yes\nStaleRetentionSec=1d\nDNSStubListener=yes\nReadEtcHosts=yes\n";

pub fn enabled() -> bool {
    fs::read_to_string(DROPIN).is_ok_and(|c| c == POLICY)
}

fn restart() -> Result<()> {
    run("systemctl", &["restart", "systemd-resolved.service"]).map(drop)
}

/// Restore the previous drop-in if resolved cannot resolve afterwards.
pub fn enable() -> Result<()> {
    let path = Path::new(DROPIN);
    let previous = fs::read(path).ok();
    atomic_write(path, POLICY.as_bytes(), 0o644)?;
    let check = restart().and_then(|()| {
        run(
            "timeout",
            &["8", "resolvectl", "--cache=no", "query", "example.com"],
        )
        .map(drop)
    });
    check.map_err(|error| {
        let _ = match &previous {
            Some(old) => atomic_write(path, old, 0o644),
            None => fs::remove_file(path).ctx("remove drop-in"),
        };
        let _ = restart();
        format!("NextDNS did not resolve; previous DNS restored: {error}")
    })
}

pub fn disable() -> Result<()> {
    if Path::new(DROPIN).exists() {
        fs::remove_file(DROPIN).ctx("remove drop-in")?;
    }
    restart()
}
