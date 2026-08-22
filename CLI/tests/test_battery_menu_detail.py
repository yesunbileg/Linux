#!/usr/bin/env python3
"""Verify a split-height battery menu pins its selected explanation above the footer."""

from __future__ import annotations

import fcntl
import os
import pty
import select
import signal
import struct
import subprocess
import termios
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CLEAR_SCREEN = b"\x1b[2J\x1b[H"


def read_until(fd: int, needle: bytes, timeout: float = 3.0) -> bytes:
    deadline = time.monotonic() + timeout
    output = bytearray()
    while time.monotonic() < deadline:
        ready, _, _ = select.select([fd], [], [], deadline - time.monotonic())
        if not ready:
            break
        output.extend(os.read(fd, 65536))
        if needle in output:
            return bytes(output)
    raise SystemExit(f"Timed out waiting for {needle!r}")


master_fd, slave_fd = pty.openpty()
fcntl.ioctl(slave_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 48, 72, 0, 0))

environment = os.environ.copy()
environment["TERM"] = "xterm-256color"
environment["YESKO_PET_DISABLE"] = "1"
environment["YESKO_AUDIO_DISABLE"] = "1"
environment["PYTHONDONTWRITEBYTECODE"] = "1"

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
    read_until(master_fd, b"HOTKEY-TO-TEXT")
    os.write(master_fd, b"\x1b[B" * 3 + b"\r")
    output = read_until(master_fd, "Одоогийн charge threshold-ийг харна".encode())
    frame = output[output.rfind(CLEAR_SCREEN) :]

    label = frame.find("Одоогийн төлөв".encode())
    detail = frame.find("Одоогийн charge threshold-ийг харна".encode())
    divider = frame.find("─".encode(), detail)
    footer = frame.find(b"Esc ", divider)
    if not (label >= 0 and label < detail < divider < footer):
        raise SystemExit("Battery detail was not pinned separately above the footer")
    if frame.count("Одоогийн charge threshold-ийг харна".encode()) != 1:
        raise SystemExit("Battery detail was rendered more than once")
finally:
    if process.poll() is None:
        process.send_signal(signal.SIGTERM)
        process.wait(timeout=3)
    os.close(master_fd)

print("PASS: battery menu detail is footer-adjacent in a split terminal")
