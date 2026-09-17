#!/usr/bin/env python3
"""Keep Alt+1 through Alt+4 reserved for clipboard history, not snippets."""

from __future__ import annotations

import re
import subprocess
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKSPACE = ROOT.parent.parent
HOTKEYS = WORKSPACE / "03-HOTKEY-TO-TEXT"
CONFIG = HOTKEYS / "hypr" / "text-hotkeys.lua"
SNIPPETS = HOTKEYS / "config" / "runtime" / "snippets"

subprocess.run([str(HOTKEYS / "bin" / "thk"), "--self-test"], check=True)
subprocess.run([str(HOTKEYS / "bin" / "text-hotkey"), "--self-test"], check=True)

config = CONFIG.read_text(encoding="utf-8")
for slot in range(1, 5):
    expected = f'text-hotkey history-{slot}'
    if expected not in config:
        raise SystemExit(f"Alt+{slot} does not route to clipboard history")

if re.search(r"text-hotkey alt-[0-9]", config):
    raise SystemExit("A numeric Alt key still routes to a saved snippet")
if list(SNIPPETS.glob("alt-[0-9].txt")):
    raise SystemExit("A numeric saved snippet remains in the active runtime")

for slot in ("5", "6", "7", "8", "9", "0"):
    if f"text-hotkey history-{slot}" in config:
        raise SystemExit(f"Alt+{slot} still routes to clipboard history")

print("PASS: Alt+1-4 are clipboard-history slots; Alt+5-0 are free for macros")

with tempfile.TemporaryDirectory() as temp:
    import sys

    sys.path.insert(0, str(HOTKEYS / "lib"))
    from yesko.hotkey import Backend

    root = Path(temp)
    snippets = root / "snippets"
    config = root / "text-hotkeys.lua"
    backend = Backend(snippets, config, HOTKEYS / "bin" / "text-hotkey", live=False)
    entry = backend.save(None, "P", "first line\nsecond line\n")
    if entry.path.read_bytes() != b"first line\nsecond line":
        raise SystemExit("Saved hotkey text still has a forced trailing newline")

print("PASS: saved hotkey text preserves internal lines without a forced trailing newline")
