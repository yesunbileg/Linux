from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import ControlError, _set_floating_geometry


class Task08MediaPageTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def test_registry_uses_dedicated_media_page(self) -> None:
        registry = self.read("qml/yesko/PageCompRegistry.qml")
        self.assertIn("Component { MediaPage {} }", registry)
        self.assertNotIn('pageTitle: "Media"', registry)

    def test_media_layout_matches_5_7_blueprint(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 5",
            "Layout.columnSpan: root.compact ? 1 : 7",
            "Layout.minimumHeight: 500",
            "DesignMetrics.responsiveValue(500, 530, 560",
            "DesignMetrics.responsiveValue(500, 560, 600",
        ):
            self.assertIn(token, page)

    def test_lyrics_preview_geometry_edit_and_safe_guides(self) -> None:
        preview = self.read("qml/yesko/visuals/LyricsPreview.qml")
        for token in (
            "DesignMetrics.responsiveValue(320, 400, 470",
            "DesignMetrics.responsiveValue(250, 300, 340",
            "Math.max(230, Math.min(330",
            "Math.max(82, Math.min(110",
            "anchors.margins: 8",
            "DragHandler", '["tl", "tr", "bl", "br"]',
            "applyRequested", "cancelRequested", "dirty",
            "screenWidth", "screenHeight",
        ):
            self.assertIn(token, preview)

    def test_lyrics_controls_preserve_text_and_backend_features(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        for token in (
            'label: "Transparent"', 'label: "Solid"',
            'tileWidth: 150', 'tileHeight: 88',
            '"Open library"', 'runAction("media", "library"',
            'runAction("media", "geometry_set"',
            'requestConfirmation(\n                "media", "reset"',
            "undoAvailable", "Undo", "resetGhost",
        ):
            self.assertIn(token, page)

    def test_geometry_backend_validates_and_persists_real_state(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            state = Path(temp) / "lyrics.json"
            state.write_text(json.dumps({"visible": True}), encoding="utf-8")
            manifest = {"state": {"floating_lyrics": str(state)}}
            with patch("yesko_control.core.load_manifest", return_value=manifest):
                result = _set_floating_geometry({"x": "120", "y": "80", "width": "500", "height": "240"})
                saved = json.loads(state.read_text(encoding="utf-8"))
                self.assertEqual(result["action"], "geometry_set")
                self.assertEqual({key: saved[key] for key in ("x", "y", "width", "height")}, {"x": 120, "y": 80, "width": 500, "height": 240})
                with self.assertRaises(ControlError):
                    _set_floating_geometry({"x": "0", "y": "0", "width": "20", "height": "20"})
                with self.assertRaises(ControlError):
                    _set_floating_geometry({"x": "bad", "y": "0", "width": "500", "height": "240"})

    def test_download_structure_exact_controls_and_supported_modes(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        for token in (
            "Layout.preferredHeight: 92", 'text: "Video link"', 'text: "Paste"',
            'label: "Video"', 'label: "Audio"', 'label: "Playlist"',
            'tileWidth: 112', 'tileHeight: 72',
            "width: 280", "orbitRadius: 112",
            'label: "Subtitles"', 'label: "Thumbnail"', 'label: "Cover"',
            'tileWidth: 84', 'tileHeight: 64',
            'text: "Choose folder"', 'text: root.activeDownload ? "Downloading…" : "Start download"',
            "Layout.preferredWidth: 176", "Layout.preferredHeight: 48",
            'return downloadQuality === "MP3" ? "audio-mp3" : "audio-m4a"',
        ):
            self.assertIn(token, page)

    def test_validator_and_start_button_use_same_boolean(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        self.assertIn("readonly property bool validUrl: backend.isValidHttpUrl(downloadUrl)", page)
        self.assertIn("if (!validUrl || backend.busy)", page)
        self.assertIn("enabled: root.validUrl && root.downloadsKnown", page)
        self.assertIn("visible: root.downloadUrl.length > 0 && !root.validUrl", page)
        self.assertNotIn("/^https?", page)

    def test_all_extras_are_structured_and_preserved(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        for key in ("subs", "thumbnail", "cover"):
            self.assertIn(f'formValue("downloads", "{key}"', page)
            self.assertIn(f'root.toggleExtra("{key}")', page)
        self.assertIn('values.join(",")', page)
        self.assertIn("extras: extrasValue()", page)
        self.assertNotIn("cover-thumbnail", page)

    def test_download_progress_never_fabricates_percent(self) -> None:
        visual = self.read("qml/yesko/visuals/DownloadVisual.qml")
        backend = self.read("qml/yesko/Backend.qml")
        for token in (
            "progressReliable", "indeterminate:",
            'root.progressReliable ? root.progress : 0',
            'root.progressReliable && ["waiting", "running"].includes(root.state)',
        ):
            self.assertIn(token, visual)
        self.assertIn("operationProgressReliable", backend)

    def test_media_states_and_folder_failure_are_explicit(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        visual = self.read("qml/yesko/visuals/DownloadVisual.qml")
        for token in (
            "Downloader is unavailable", "Paste a link", "Ready", "Waiting", "Downloading",
            "Downloaded", "Cancelled", "Download failed",
            "The save folder is not accessible", "Download complete", "Download cancelled",
            "Download failed", "outputInaccessible",
        ):
            self.assertIn(token, page + visual)

    def test_form_and_page_state_persist(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        backend = self.read("qml/yesko/Backend.qml")
        pages = self.read("qml/yesko/Pages.qml")
        self.assertIn('formValue("downloads", "url"', page)
        self.assertIn('setFormValue("downloads", "url"', page)
        self.assertIn("formState", backend)
        self.assertIn("pageCache", pages)
        self.assertNotIn("currentItem.destroy()", pages)

    def test_media_focus_and_accessibility_contract(self) -> None:
        page = self.read("qml/yesko/pages/MediaPage.qml")
        preview = self.read("qml/yesko/visuals/LyricsPreview.qml")
        self.assertIn('backend.requestedFocusControl === "download-url"', page)
        self.assertIn("urlField.forceActiveFocus()", page)
        self.assertIn("Accessible.role: Accessible.Grip", preview)
        self.assertIn("Accessible.name:", preview)


if __name__ == "__main__":
    unittest.main()
