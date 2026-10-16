#!/usr/bin/env python3
"""Small behavior checks for the dependency-free shared YESKO UI helpers."""

from __future__ import annotations

import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_dashboard.ui import (
    MenuItem,
    TableItem,
    breadcrumb,
    menu_detail_lines,
    menu_lines,
    nav_footer,
    selection_composer,
    table_section,
)


def plain(lines: list[str]) -> str:
    return "\n".join(lines).replace("\x1b[0m", "")


assert breadcrumb(("Нүүр", "Hotkeys"), 40) == "Нүүр › Hotkeys"
assert "? Тусламж" not in nav_footer(help=False)
assert "M Хөгжим" in nav_footer(extra=("M Хөгжим",), help=False)

menu = menu_lines(
    (MenuItem("Нэг", "Тайлбар"), MenuItem("Хоёр", "Өөр тайлбар")),
    0,
    64,
)
assert "Нэг" in plain(menu)
assert "\x1b[48;2;82;145;220m" in menu[0]
assert "Тайлбар" not in plain(menu)
assert "Тайлбар" in plain(menu_detail_lines((MenuItem("Нэг", "Тайлбар"),), 0, 64))

compact_table = table_section(
    "OWN TOOLS",
    (TableItem("1", "HOTKEY-TO-TEXT", "thk", "Товчлол", "⌨️"),),
    "1",
    64,
    headers=False,
    compact=True,
)
assert "OWN TOOLS" in plain(compact_table)
assert "HOTKEY-TO-TEXT" in plain(compact_table)
assert "⌨️" in plain(compact_table)
assert "\x1b[48;2;82;145;220m" in compact_table[-1]
assert "Tool" not in plain(compact_table)
assert "Товчлол" not in plain(compact_table)
assert "\x1b[48;2;36;36;36m" in selection_composer("1 HOTKEY-TO-TEXT · thk", 80)

wide_table = table_section(
    "OWN TOOLS",
    (TableItem("1", "HOTKEY-TO-TEXT", "thk", "Товчлол", "⌨️"),),
    "1",
    100,
)
assert "Tool" in plain(wide_table)
assert "CLI" in plain(wide_table)

print("PASS: shared YESKO UI helpers")
