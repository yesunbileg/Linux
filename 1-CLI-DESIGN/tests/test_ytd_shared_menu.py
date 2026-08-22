#!/usr/bin/env python3
"""Verify the YTD format chooser uses the shared YESKO shell."""

from __future__ import annotations

import importlib.machinery
import importlib.util
import sys
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
YTD = ROOT.parent / "10-YOUTUBE-DOWNLOADER" / "bin" / "ytd"

loader = importlib.machinery.SourceFileLoader("ytd_test_module", str(YTD))
spec = importlib.util.spec_from_loader(loader.name, loader)
if spec is None:
    raise SystemExit("Could not load ytd module")
module = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = module
loader.exec_module(module)

captured: dict[str, object] = {}


def capture(lines: list[str], pose: str, **kwargs: object) -> list[str]:
    captured["lines"] = lines
    captured["pose"] = pose
    captured["above_divider_lines"] = kwargs.get("above_divider_lines")
    return lines


module.draw_ytd_entry = capture
module.draw_download_type_menu(
    [module.MenuItem("Видео 1080p", "MP4", "video-1080")],
    0,
    {"video-1080": "120 MB"},
    "Хэмжээг уншиж байна.",
)

rendered = "\n".join(captured["lines"])
assert "YOUTUBE-DOWNLOADER" in rendered
assert "Нүүр › YouTube › Формат сонгох" in rendered
assert "Видео 1080p" in rendered
assert "120 MB" in rendered
assert "Enter/→ Сонгох" in rendered
assert captured["pose"] == "wave"
assert captured["above_divider_lines"] == 1

prompt_capture: dict[str, object] = {}


def capture_url_screen(lines: list[str], pose: str, **kwargs: object) -> list[str]:
    prompt_capture["lines"] = lines
    return lines


def cancel_url_input(prompt: str, *, row: int | None = None, column: int = 1) -> None:
    prompt_capture["prompt"] = prompt
    prompt_capture["row"] = row
    prompt_capture["column"] = column
    return None


module.clipboard_url = lambda: ""
module.draw_ytd_entry = capture_url_screen
module.read_line_navigation = cancel_url_input
try:
    module.prompt_url()
except module.BackRequested:
    pass
else:
    raise SystemExit("URL prompt did not return to its parent when input was cancelled")

url_lines = prompt_capture["lines"]
assert url_lines.count(" ") == 1
assert not any(line.startswith("  URL:") for line in url_lines)
assert prompt_capture["prompt"] == "  URL: "

print("PASS: YTD format chooser shared UI")
