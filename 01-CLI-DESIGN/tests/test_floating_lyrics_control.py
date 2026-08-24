#!/usr/bin/env python3
"""Verify that Lyrics is owned by YESKO and Caelestia stays stock."""

from pathlib import Path


TERMINAL_WORKSPACE = Path(__file__).resolve().parents[2]
YESKO = TERMINAL_WORKSPACE / "02-GUI-DESIGN"
STOCK = Path("/etc/xdg/quickshell/caelestia")
LOCAL = Path.home() / ".config/quickshell/caelestia"

section = (YESKO / "qml/yesko/components/LyricsSection.qml").read_text(encoding="utf-8")
overlay_host = (
    YESKO / "qml/yesko/components/LyricsOverlayHost.qml"
).read_text(encoding="utf-8")
floating_panel = (
    YESKO / "qml/yesko/components/FloatingLyricsPanel.qml"
).read_text(encoding="utf-8")
library_menu = (
    YESKO / "qml/yesko/components/LyricsLibraryMenu.qml"
).read_text(encoding="utf-8")
media = (YESKO / "qml/yesko/pages/MediaPage.qml").read_text(encoding="utf-8")
assert "LyricsSection" in media
for token in ("library_import", "library_paste", "library_youtube", "library_save", "library_open", "Transparent background"):
    assert token in library_menu, token
assert "FloatingLyricsPanel" in overlay_host
assert "FloatingLyricsDragProxy" in overlay_host
assert "YeskoLyricList" in floating_panel

for relative in (
    "modules/dashboard/Media.qml",
    "modules/dashboard/media/LyricsAndSelector.qml",
    "modules/dashboard/media/LyricList.qml",
    "modules/drawers/Interactions.qml",
    "modules/drawers/Panels.qml",
    "modules/drawers/Regions.qml",
):
    assert (STOCK / relative).read_text(encoding="utf-8") == (LOCAL / relative).read_text(encoding="utf-8"), relative

for relative in (
    "services/FloatingLyrics.qml",
    "services/LocalLyrics.qml",
    "modules/dashboard/FloatingLyricsPanel.qml",
    "modules/dashboard/FloatingLyricsDragProxy.qml",
    "modules/dashboard/media/LyricsLibraryMenu.qml",
):
    assert not (LOCAL / relative).exists(), relative

reapply = (
    TERMINAL_WORKSPACE / "14-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop"
).read_text(encoding="utf-8")
assert "caelestia-floating-lyrics.patch" not in reapply

print("PASS: YESKO owns Lyrics controls and Caelestia Media is stock")
