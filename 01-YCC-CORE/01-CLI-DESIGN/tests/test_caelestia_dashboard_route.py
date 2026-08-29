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
routing.open_syncthing_web_gui = lambda: routing_calls.append("syncthing")

routing.open_option(3)
routing.open_option(4)

assert routing_calls == ["caelestia", "syncthing"]


folder = make_dashboard([
    ("enter", ""),
    ("text", "2"),
    ("left", ""),
])
folder_calls: list[str] = []
folder.wallpaper_control_menu = lambda: folder_calls.append("wallpaper")
folder.other_menu = lambda: folder_calls.append("other")
folder.caelestia_menu()

assert folder_calls == ["wallpaper", "other"]
assert any(
    "WALLPAPER-CONTROL" in line
    for frame in folder.terminal.frames
    for line in frame
)
wallpaper = make_dashboard([
    ("text", "1"),
    ("text", "7"),
])
actions: list[str] = []
wallpaper.run_wallpaper_action = actions.append
wallpaper.wallpaper_control_menu()

assert actions == ["status"]
assert any(
    "RESTORE LATEST BACKUP" in line
    for frame in wallpaper.terminal.frames
    for line in frame
)


confirmation = make_dashboard([("enter", "")])
assert confirmation.confirm_action("TEST", "TEST") is False


read_only = make_dashboard([])
captured: list[tuple[str, tuple[str, ...]]] = []


def record_output(
    title: str,
    command: list[str],
    **_kwargs: object,
) -> None:
    captured.append((title, tuple(command)))


read_only.run_output_viewer = record_output

for action in ("status", "check", "backups", "self-test"):
    read_only.run_wallpaper_action(action)

assert [command[-1] for _title, command in captured] == [
    "--status",
    "--check",
    "--show-backups",
    "--self-test",
]


cancelled = make_dashboard([])
cancelled.confirm_action = lambda *_args, **_kwargs: False
cancelled.run_cooked = lambda *_args, **_kwargs: (_ for _ in ()).throw(
    AssertionError("Cancelled APPLY/RESTORE action executed")
)

cancelled.run_wallpaper_action("apply")
cancelled.run_wallpaper_action("restore")

assert module.WALLPAPER_TOOL.name == "caelestia-reapply-wallpaper-loop"

print(
    "PASS: OWN TOOLS -> CAELESTIA -> "
    "WALLPAPER-CONTROL fake-terminal behavior"
)
