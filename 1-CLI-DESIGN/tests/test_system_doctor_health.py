#!/usr/bin/env python3
"""Exercise 12-SYSTEM-DOCTOR's read-only health-check classifications."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
DOCTOR = ROOT.parent / "12-SYSTEM-DOCTOR" / "bin" / "doc"

loader = importlib.machinery.SourceFileLoader("system_doctor_test", str(DOCTOR))
spec = importlib.util.spec_from_loader(loader.name, loader)
if spec is None:
    raise SystemExit("Could not load 12-SYSTEM-DOCTOR")
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
loader.exec_module(module)

assert module.output_summary("one\n two\n") == "one | two"
assert module.run_command([sys.executable, "-c", "print('alive')"]).returncode == 0
assert module.command_check(
    "test", "pass", [sys.executable, "-c", "print('PASS')"], expected="PASS"
).level == "PASS"
assert module.command_check(
    "test", "fail", [sys.executable, "-c", "raise SystemExit(4)"]
).level == "FAIL"
assert module.interactive_ui_check(
    "test UI",
    [sys.executable, "-c", "import sys; print('READY', flush=True); sys.stdin.read(1)"],
    "READY",
    exit_input=b"\n",
).level == "PASS"

original_run_command = module.run_command


def inactive_sync(command: list[str], timeout: float = 8.0):
    assert command == ["systemctl", "--user", "is-active", "syncthing.service"]
    return module.CommandResult(3, "inactive")


module.run_command = inactive_sync
try:
    sync = module.syncthing_checks()
finally:
    module.run_command = original_run_command

assert sync == [module.Check("LIVE SYNC", "WARN", "Syncthing service", "service inactive · Web GUI unavailable")]


def active_battery_timer(command: list[str], timeout: float = 8.0):
    assert command == ["systemctl", "is-active", "yesko-battery-auto-switch.timer"]
    return module.CommandResult(0, "active")


module.run_command = active_battery_timer
try:
    battery_timer = module.battery_auto_switch_checks()
finally:
    module.run_command = original_run_command

assert battery_timer == [
    module.Check(
        "LIVE BATTERY",
        "PASS",
        "100% to 80% auto-switch timer",
        "active; checks once per minute and notifies before enabling 80% protection",
    )
]

source = DOCTOR.read_text(encoding="utf-8")
for required_probe in (
    "Hyprland config",
    "Alt text hotkeys",
    "Hotkey history dependencies",
    "Native Hyprland IPC latency",
    "Clipboard history slots",
    "History transaction filter",
    "Raw touchpad reader service",
    "Gesture to Hyprland bridge",
    "YouTube dependencies",
    "YouTube metadata",
    "END-TO-END UI",
    "MANUAL ACTIONS",
    "FULL ACTIONS",
    "--full",
    "--touchpad-test",
    "--hotkey-test",
    "Battery hardware read",
    "100% to 80% auto-switch timer",
    "ZUGEER-ALIGN self-test",
    "DNS control self-test",
    "DNS control status",
    "Wallpaper control self-test",
    "Caelestia patch compatibility",
    "Caelestia patch status",
    "Physical wallpaper scroll",
    "Floating lyrics drag/drop",
    "Syncthing service",
    "Hermes",
):
    assert required_probe in source

print("PASS: SYSTEM-DOCTOR classifies live checks, failures, and warnings")
