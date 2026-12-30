#!/usr/bin/env python3
"""Test nested CAELESTIA menus without opening a terminal UI or PTY."""

from __future__ import annotations

import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_dashboard import dashboard as module  # noqa: E402


class FakeTerminal:
    def __init__(self, events: list[tuple[str, str]]) -> None:
        self.events = list(events)
        self.frames: list[list[str]] = []

    @staticmethod
    def size() -> tuple[int, int]:
        return 40, 120

    def draw(self, lines: list[str], **_kwargs: object) -> None:
        self.frames.append(lines)

    def read_event(self) -> tuple[str, str]:
        if not self.events:
            raise AssertionError("FakeTerminal event queue exhausted")
        return self.events.pop(0)


def make_dashboard(events: list[tuple[str, str]]) -> module.Dashboard:
    dashboard = object.__new__(module.Dashboard)
    dashboard.terminal = FakeTerminal(events)
    return dashboard


routing = make_dashboard([])
routing_calls: list[str] = []
routing.caelestia_menu = lambda: routing_calls.append("caelestia")
assert not hasattr(module.Dashboard, "open_syncthing_web_gui")

routing.open_option(3)
try:
    routing.open_option(4)
except module.DashboardError:
    pass
else:
    raise AssertionError("Retired fifth route still available")

assert routing_calls == ["caelestia"]


folder = make_dashboard([])
called = []
folder.other_menu = lambda: called.append("checklist")
folder.caelestia_menu()
assert called == ["checklist"]
assert not hasattr(module.Dashboard, "wallpaper_control_menu")
assert not hasattr(module.Dashboard, "run_wallpaper_action")
print("PASS: Caelestia checklist route; retired wallpaper actions are absent")
