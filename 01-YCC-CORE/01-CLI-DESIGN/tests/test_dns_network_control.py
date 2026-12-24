#!/usr/bin/env python3
"""Exercise dnsctl mutations against a temporary drop-in, never /etc."""

from __future__ import annotations

import os
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DNS_PROJECT = ROOT.parent / "05-SYSTEM-DOCTOR" / "06-DNS-NETWORK-CONTROL"
TOOL = DNS_PROJECT / "bin" / "dnsctl"
TEMPLATE = DNS_PROJECT / "systemd" / "70-nextdns-primary.conf"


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

source = TOOL.read_text(encoding="utf-8")
assert "sudo -v" not in source
assert 'sudo "$@"' not in source
assert "pkexec" in source
assert 'DNSCTL_STATE_DIR:-/var/lib/yesko-dns-network-control' in source
assert 'DNSCTL_STATE_DIR:-$PROJECT_ROOT/state' not in source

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
        "DNSCTL_FALLBACK_STATE_DIR": str(temporary_root / "fallback-state"),
        "DNSCTL_UNIT_DIR": str(temporary_root / "units"),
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
    fake_bin = temporary_root / "bin"
    fake_bin.mkdir()
    for name, code in {
        "openssl": '#!/bin/sh\nprintf "%s\\n" "$*" > "$DNS_TEST_TLS_ARGS"\nprintf "Verification: OK\\n"\n',
        "resolvectl": '#!/bin/sh\ncase "$*" in *query*) printf "%s\\n" "$*" > "$DNS_TEST_QUERY_ARGS"; exit "${DNS_TEST_QUERY_RC:-0}";; *) exit 0;; esac\n',
        "systemctl": '#!/bin/sh\necho active\n',
    }.items():
        path = fake_bin / name
        path.write_text(code)
        path.chmod(0o755)
    env.update(PATH=f"{fake_bin}:{os.environ['PATH']}",
               DNS_TEST_TLS_ARGS=str(temporary_root / "tls-args"),
               DNS_TEST_QUERY_ARGS=str(temporary_root / "query-args"))
    assert "PASS: system resolver" in run("check", env)
    assert "-verify_hostname" in (temporary_root / "tls-args").read_text()
    assert "-verify_return_error" in (temporary_root / "tls-args").read_text()
    assert "--cache=no" in (temporary_root / "query-args").read_text()
    failed = subprocess.run([str(TOOL), "check"], env={**env, "DNS_TEST_QUERY_RC": "1"}, capture_output=True, text=True)
    assert failed.returncode != 0, failed.stdout
    assert "FAIL: system resolver" in failed.stderr


print("PASS: dnsctl isolated on/off/rollback behavior")
