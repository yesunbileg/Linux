#!/usr/bin/env python3
"""Exercise dnsctl mutations against a temporary drop-in, never /etc."""

from __future__ import annotations

import os
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKSPACE_ROOT = ROOT.parent
TOOL = WORKSPACE_ROOT / "12-DNS-NETWORK-CONTROL" / "bin" / "dnsctl"
TEMPLATE = WORKSPACE_ROOT / "12-DNS-NETWORK-CONTROL" / "systemd" / "70-nextdns-primary.conf"


def run(action: str, env: dict[str, str]) -> str:
    result = subprocess.run(
        [str(TOOL), action],
        check=True,
        text=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        env=env,
    )
    return result.stdout


assert "PASS:" in run("--self-test", os.environ.copy())

with tempfile.TemporaryDirectory() as temporary_directory:
    temporary_root = Path(temporary_directory)
    dropin = temporary_root / "70-nextdns-primary.conf"
    original = "[Resolve]\nDNS=192.0.2.53\nDNSOverTLS=no\n"
    dropin.write_text(original, encoding="utf-8")
    env = {
        **os.environ,
        "DNSCTL_TEST_ROOT": "1",
        "DNSCTL_SYSTEM_DROPIN": str(dropin),
        "DNSCTL_STATE_DIR": str(temporary_root / "state"),
    }

    assert "enabled" in run("on", env)
    assert dropin.read_text(encoding="utf-8") == TEMPLATE.read_text(encoding="utf-8")

    assert "restored" in run("rollback", env)
    assert dropin.read_text(encoding="utf-8") == original

    assert "enabled" in run("on", env)
    assert "disabled" in run("off", env)
    assert not dropin.exists()

    assert "restored" in run("rollback", env)
    assert dropin.read_text(encoding="utf-8") == TEMPLATE.read_text(encoding="utf-8")

print("PASS: dnsctl isolated on/off/rollback behavior")
