#!/usr/bin/env python3
"""Exercise the SUDO-SESSION-CONTROL route without changing sudo policy."""

from __future__ import annotations

import fcntl
import os
import pty
import select
import subprocess
import termios
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]


def read_until(fd: int, needle: bytes, timeout: float = 3.0) -> bytes:
    deadline = time.monotonic() + timeout
    output = bytearray()
    while time.monotonic() < deadline:
        ready, _, _ = select.select([fd], [], [], deadline - time.monotonic())
        if ready:
            output.extend(os.read(fd, 65536))
            if needle in output:
                return bytes(output)
    raise SystemExit(f"Timed out waiting for {needle!r}")


master_fd, slave_fd = pty.openpty()
fcntl.ioctl(slave_fd, termios.TIOCSWINSZ, b"\x26\x00\x64\x00\x00\x00\x00\x00")
environment = {
    **os.environ,
    "TERM": "xterm-256color",
    "YESKO_PET_DISABLE": "1",
    "YESKO_AUDIO_DISABLE": "1",
    "PYTHONDONTWRITEBYTECODE": "1",
}
process = subprocess.Popen(
    [str(ROOT / "bin" / "yesko")],
    stdin=slave_fd,
    stdout=slave_fd,
    stderr=slave_fd,
    env=environment,
    close_fds=True,
)
os.close(slave_fd)

try:
    read_until(master_fd, b"TERMINAL-DASHBOARD")
    os.write(master_fd, b"8")
    sudo_screen = read_until(master_fd, b"SUDO-SESSION-CONTROL")
    if b"Password" not in sudo_screen or b"SYSTEM DEFAULT" not in sudo_screen:
        raise SystemExit("Sudo session menu did not expose its safe controls")

    os.write(master_fd, b"\x1b[D")
    read_until(master_fd, b"TERMINAL-DASHBOARD")
    os.write(master_fd, b"\x1b")
    if process.wait(timeout=3) != 130:
        raise SystemExit("Dashboard did not close cleanly after sudo route test")
finally:
    if process.poll() is None:
        process.terminate()
        process.wait(timeout=3)
    os.close(master_fd)

print("PASS: Dashboard opens SUDO-SESSION-CONTROL as own tool 8")
