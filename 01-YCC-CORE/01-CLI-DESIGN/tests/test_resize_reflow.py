#!/usr/bin/env python3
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
SELECTED_BLUE = b"\x1b[48;2;82;145;220m\x1b[30m\x1b[1m  \xe2\x80\xba 1."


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

    raise SystemExit(f"Timed out waiting for terminal output: {needle!r}")


def assert_footer_at_bottom(frame: bytes, height: int) -> None:
    footer = frame.rfind(b"Esc ")
    if footer < 0 or frame[:footer].count(b"\r\n") < height - 1:
        raise SystemExit("Dashboard footer did not stay on the terminal bottom row")


master_fd, slave_fd = pty.openpty()
fcntl.ioctl(slave_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 27, 64, 0, 0))

env = os.environ.copy()
env["TERM"] = "xterm-256color"
env["YESKO_PET_DISABLE"] = "1"
env["YESKO_AUDIO_DISABLE"] = "1"
env["PYTHONDONTWRITEBYTECODE"] = "1"

process = subprocess.Popen(
    [str(ROOT / "bin" / "yesko")],
    stdin=slave_fd,
    stdout=slave_fd,
    stderr=slave_fd,
    env=env,
    close_fds=True,
)
os.close(slave_fd)

try:
    initial = read_until(master_fd, b"Esc ")
    initial_rows = initial.split(b"\r\n")
    selected_row = next(
        index for index, row in enumerate(initial_rows) if SELECTED_BLUE in row
    )
    if (
        CLEAR_SCREEN not in initial
        or SELECTED_BLUE not in initial
        or b"YCC" not in initial
        or b"OWN TOOLS" in initial
        or b"PORTAL" in initial
        or b"TERMINAL-DASHBOARD" in initial
        or b"M " not in initial
        or b"\x1b[48;2;36;36;36m" not in initial
        or not (27 // 3 <= selected_row <= (27 * 2) // 3)
    ):
        raise SystemExit("Initial render did not use the centered SC-style feature chooser")
    assert_footer_at_bottom(initial, 27)

    os.write(master_fd, b"5")
    compact_detail = read_until(master_fd, b"Esc ")
    compact_frame = compact_detail[compact_detail.rfind(CLEAR_SCREEN) :]
    detail = compact_frame.find(b"NextDNS DoT")
    divider = compact_frame.find("─".encode(), detail)
    footer = compact_frame.find(b"Esc ", divider)
    if not (detail >= 0 and detail < divider < footer):
        raise SystemExit("Compact description was not placed above the footer divider")

    fcntl.ioctl(master_fd, termios.TIOCSWINSZ, struct.pack("HHHH", 32, 90, 0, 0))
    os.kill(process.pid, signal.SIGWINCH)

    reflow = read_until(master_fd, b"Esc ")
    if CLEAR_SCREEN not in reflow or b"\x1b[48;2;82;145;220m\x1b[30m\x1b[1m" not in reflow:
        raise SystemExit("SIGWINCH did not trigger a styled dashboard reflow")
    assert_footer_at_bottom(reflow, 32)

    os.write(master_fd, b"\x1b")
    if process.wait(timeout=3) != 130:
        raise SystemExit("Dashboard did not exit cleanly after the reflow test")
finally:
    if process.poll() is None:
        process.terminate()
        process.wait(timeout=3)
    os.close(master_fd)

print("PASS: SIGWINCH automatic reflow preserves selected blue style")
