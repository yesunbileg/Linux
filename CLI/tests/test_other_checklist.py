#!/usr/bin/env python3
"""Exercise OTHER's project-local checklist state and Space toggle."""

from __future__ import annotations

import fcntl
import json
import os
import pty
import select
import struct
import subprocess
import sys
import tempfile
import termios
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_dashboard.dashboard import (  # noqa: E402
    OtherChecklistItem,
    load_other_checklist,
    save_other_checklist,
)


with tempfile.TemporaryDirectory(prefix="yesko-other-test.") as directory:
    state_path = Path(directory) / "other-checklist.json"
    assert load_other_checklist(state_path) == []
    save_other_checklist([OtherChecklistItem("Туршилтын жижиг тохиргоо")], state_path)
    assert load_other_checklist(state_path) == [
        OtherChecklistItem("Туршилтын жижиг тохиргоо", False)
    ]

    master, slave = pty.openpty()
    fcntl.ioctl(slave, termios.TIOCSWINSZ, struct.pack("HHHH", 28, 100, 0, 0))
    environment = os.environ | {
        "TERM": "xterm-256color",
        "YESKO_PET_DISABLE": "1",
        "YESKO_AUDIO_DISABLE": "1",
        "YESKO_OTHER_CHECKLIST_PATH": str(state_path),
    }
    process = subprocess.Popen(
        [str(ROOT / "bin" / "yesko")],
        stdin=slave,
        stdout=slave,
        stderr=slave,
        env=environment,
        start_new_session=True,
    )
    os.close(slave)

    def wait_for(marker: bytes, timeout: float = 4.0) -> None:
        deadline = time.monotonic() + timeout
        captured = bytearray()
        while time.monotonic() < deadline:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                captured.extend(os.read(master, 65536))
            if marker in captured:
                return
        raise SystemExit(f"OTHER UI did not render {marker!r}")

    try:
        wait_for(b"TERMINAL-DASHBOARD")
        os.write(master, b"7")
        wait_for(b"CAELESTIA")
        os.write(master, b"3")
        wait_for(b"Space ON/OFF")
        os.write(master, b" ")
        wait_for("☑".encode())
        os.write(master, b"\x1b[D")
        wait_for(b"CAELESTIA")
        os.write(master, b"\x1b[D")
        wait_for(b"TERMINAL-DASHBOARD")
        os.write(master, b"\x1b")
        if process.wait(timeout=3) != 130:
            raise SystemExit("OTHER test did not exit Dashboard cleanly")
    finally:
        if process.poll() is None:
            process.terminate()
            process.wait(timeout=2)
        os.close(master)

    state = json.loads(state_path.read_text(encoding="utf-8"))
    assert state["items"] == [{"label": "Туршилтын жижиг тохиргоо", "checked": True}]

print("PASS: OTHER checklist saves and Space toggles the selected item")
