#!/usr/bin/env python3
"""Ensure D immediately acknowledges a System Doctor launch."""

from __future__ import annotations

import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_dashboard import dashboard as module  # noqa: E402


class FakeTerminal:
    def __init__(self) -> None:
        self.frames: list[list[str]] = []

    @staticmethod
    def size() -> tuple[int, int]:
        return 32, 100

    def draw(self, lines: list[str], **_kwargs: object) -> None:
        self.frames.append(lines)


dashboard = object.__new__(module.Dashboard)
dashboard.terminal = FakeTerminal()
viewer_calls: list[tuple[str, list[str]]] = []
dashboard.run_output_viewer = lambda title, command, **_kwargs: viewer_calls.append(
    (title, command)
)

dashboard.run_doctor()

assert viewer_calls == [("SYSTEM-DOCTOR", [str(module.DOCTOR_TOOL)])]
assert any(
    "Шалгалтууд ажиллаж байна" in line
    for frame in dashboard.terminal.frames
    for line in frame
)

print("PASS: D immediately renders System Doctor loading feedback")
