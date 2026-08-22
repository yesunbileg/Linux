"""Session-scoped background audio process."""

from __future__ import annotations

import contextlib
import os
import shutil
import signal
import subprocess
from pathlib import Path


class SessionAudio:
    """One music process for the lifetime of an interactive YESKO session."""

    def __init__(self, audio_path: Path) -> None:
        self.audio_path = audio_path
        self.process: subprocess.Popen[bytes] | None = None
        self.paused = False

    def available(self) -> bool:
        return (
            os.environ.get("YESKO_AUDIO_DISABLE") != "1"
            and self.audio_path.is_file()
            and shutil.which("mpv") is not None
        )

    def start(self) -> None:
        if not self.available():
            return
        if self.process is not None and self.process.poll() is None:
            return
        try:
            self.process = subprocess.Popen(
                [
                    "mpv",
                    "--no-video",
                    "--no-terminal",
                    "--really-quiet",
                    "--keep-open=no",
                    str(self.audio_path),
                ],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            self.process = None
        self.paused = False

    def toggle_pause(self) -> None:
        if self.process is None or self.process.poll() is not None:
            self.start()
            return
        try:
            os.kill(self.process.pid, signal.SIGCONT if self.paused else signal.SIGSTOP)
            self.paused = not self.paused
        except OSError:
            self.process = None
            self.paused = False

    def status_text(self) -> str:
        if not self.available():
            return "Хөгжим: боломжгүй"
        if self.process is None or self.process.poll() is not None:
            return "Хөгжим: унтарсан"
        return "Хөгжим: pause" if self.paused else "Хөгжим: тоглож байна"

    def stop(self) -> None:
        if self.process is None or self.process.poll() is not None:
            return
        if self.paused:
            with contextlib.suppress(OSError):
                os.kill(self.process.pid, signal.SIGCONT)
        self.process.terminate()
        try:
            self.process.wait(timeout=1)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait(timeout=1)
        self.paused = False
