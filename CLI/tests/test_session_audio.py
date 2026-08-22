#!/usr/bin/env python3
"""Exercise Dashboard pause/resume without emitting real audio."""

from __future__ import annotations

import os
import stat
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_dashboard.dashboard import SessionAudio


with tempfile.TemporaryDirectory() as directory:
    work = Path(directory)
    audio = work / "sample.m4a"
    audio.touch()
    player = work / "mpv"
    player.write_text("#!/bin/sh\nexec sleep 60\n", encoding="utf-8")
    player.chmod(player.stat().st_mode | stat.S_IXUSR)

    old_path = os.environ.get("PATH", "")
    old_disable = os.environ.pop("YESKO_AUDIO_DISABLE", None)
    os.environ["PATH"] = f"{work}{os.pathsep}{old_path}"
    try:
        session = SessionAudio(audio)
        session.toggle_pause()
        assert session.status_text() == "Хөгжим: тоглож байна"
        assert session.process is not None
        pid = session.process.pid

        session.toggle_pause()
        assert session.status_text() == "Хөгжим: pause"
        assert session.process is not None and session.process.pid == pid

        session.toggle_pause()
        assert session.status_text() == "Хөгжим: тоглож байна"
        assert session.process is not None and session.process.pid == pid
        session.stop()
    finally:
        os.environ["PATH"] = old_path
        if old_disable is not None:
            os.environ["YESKO_AUDIO_DISABLE"] = old_disable

print("PASS: Dashboard M pause/resume control")
