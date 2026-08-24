#!/usr/bin/env python3
"""Keep every Dashboard-owned menu on the footer-adjacent detail contract."""

from __future__ import annotations

from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKSPACE = ROOT.parent

MENU_SCREENS = {
    ROOT / "src" / "yesko_dashboard" / "dashboard.py": "BATTERY-CONTROL",
    WORKSPACE / "05-HOTKEY-TO-TEXT" / "lib" / "yesko" / "hotkey.py": "HOTKEY-TO-TEXT",
    WORKSPACE / "06-TOUCHPAD-GESTURES" / "lib" / "touchpad_gestures.py": "TOUCHPAD-GESTURES",
    WORKSPACE / "09-YOUTUBE-DOWNLOADER" / "bin" / "ytd": "YOUTUBE-DOWNLOADER",
}

for path, name in MENU_SCREENS.items():
    source = path.read_text(encoding="utf-8")
    if "menu_detail_lines" not in source:
        raise SystemExit(f"{name} does not render its selected menu detail separately")
    if "above_divider_lines=len(detail_lines)" not in source:
        raise SystemExit(f"{name} does not pin its selected menu detail above the footer")

for path in (
    ROOT / "src" / "yesko_dashboard" / "dashboard.py",
    ROOT / "src" / "yesko_dashboard" / "standalone.py",
    WORKSPACE / "05-HOTKEY-TO-TEXT" / "lib" / "yesko" / "hotkey.py",
    WORKSPACE / "06-TOUCHPAD-GESTURES" / "lib" / "touchpad_gestures.py",
):
    source = path.read_text(encoding="utf-8")
    if 'self.write("\\x1b[H" + "\\r\\n".join' in source or 'write("\\x1b[H" + "\\r\\n".join' in source:
        raise SystemExit(f"{path.name} redraws text after placing the pet")

print("PASS: all owned menu tools use footer details without pet redraws")
