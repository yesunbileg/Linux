from __future__ import annotations

import json
import os
import struct
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import frame_list, tools_status


class Task12ToolsTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def png_header(self, width: int, height: int) -> bytes:
        return b"\x89PNG\r\n\x1a\n" + struct.pack(">I", 13) + b"IHDR" + struct.pack(">II", width, height)

    def test_dedicated_tools_visuals_without_action_rows(self) -> None:
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        registry = self.read("qml/yesko/PageCompRegistry.qml")
        self.assertIn("Component { ToolsPage {} }", registry)
        self.assertIn("LauncherDock", page)
        self.assertIn("AlignCanvas", page)
        self.assertNotIn("ActionRow", page)

    def test_exact_layout_geometry_and_responsive_columns(self) -> None:
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 12",
            "Layout.minimumHeight: 150",
            "Layout.columnSpan: root.compact ? 1 : 8",
            "Layout.columnSpan: root.compact ? 1 : 4",
            "DesignMetrics.responsiveValue(520, 650, 760",
            "DesignMetrics.responsiveValue(360, 440, 520",
        ):
            self.assertIn(token, page)

    def test_launcher_dock_has_distinct_tiles_states_and_motion(self) -> None:
        dock = self.read("qml/yesko/visuals/LauncherDock.qml")
        for token in (
            'label: "Syncthing"', 'label: "Codex"', 'label: "Claude"', 'label: "Gemini"',
            "Layout.minimumWidth: 150", "Layout.preferredWidth: 170", "Layout.maximumWidth: 180",
            "Layout.preferredHeight: 124", "Layout.preferredWidth: 48", "Layout.preferredHeight: 48",
            '"Not installed"', "opacity: tile.available ? 1 : 0.50",
            "? -2 : 0", "? MotionTokens.pressedScale : 1",
            "root.reducedMotion ? MotionTokens.reducedFade : 120", "Accessible.role: Accessible.Button",
        ):
            self.assertIn(token, dock)
        self.assertNotIn('text: "Open"', dock)

    def test_tool_svg_assets_are_original_layered_registered_and_used(self) -> None:
        names = ["tools_syncthing", "tools_codex", "tools_claude", "tools_gemini"]
        metadata = json.loads(self.read("qml/yesko/assets/asset-metadata.json"))
        registered = {item["name"] for item in metadata["assets"]}
        dock = self.read("qml/yesko/visuals/LauncherDock.qml")
        for name in names:
            path = ROOT / "qml/yesko/assets/svg/tools" / f"{name}.svg"
            self.assertTrue(path.is_file(), name)
            svg = path.read_text(encoding="utf-8")
            self.assertIn("viewBox=", svg)
            self.assertNotIn("<text", svg.lower())
            self.assertNotIn("<image", svg.lower())
            self.assertIn(name, registered)
            self.assertIn(name, dock)

    def test_tools_status_reports_individual_availability_without_optional_failure(self) -> None:
        command_paths = {"align": "/tmp/align", "doctor": "/tmp/doctor"}
        real_exists = Path.exists

        def fake_exists(path: Path) -> bool:
            if str(path) in command_paths.values():
                return True
            return real_exists(path)

        def fake_which(name: str) -> str | None:
            return {"syncthing": "/usr/bin/syncthing", "codex": "/usr/bin/codex", "foot": "/usr/bin/foot"}.get(name)

        with patch("yesko_control.core._command", side_effect=lambda name: command_paths.get(name, f"/tmp/{name}")), \
             patch("yesko_control.core.shutil.which", side_effect=fake_which), \
             patch.object(Path, "exists", fake_exists):
            result = tools_status()

        self.assertTrue(result["ok"])
        self.assertTrue(result["required_ok"])
        self.assertTrue(result["tools"]["syncthing"])
        self.assertTrue(result["tools"]["codex"])
        self.assertFalse(result["tools"]["claude"])
        self.assertFalse(result["tools"]["gemini"])
        self.assertTrue(result["tools"]["terminal"])

    def test_frame_list_is_natural_sorted_safe_structured_and_skips_invalid(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            folder = Path(raw)
            (folder / "frame10.png").write_bytes(self.png_header(100, 200))
            (folder / "frame2.png").write_bytes(self.png_header(20, 40))
            (folder / "frame1.PNG").write_bytes(self.png_header(10, 30))
            (folder / "broken.png").write_bytes(b"not a png")
            (folder / "note.txt").write_text("ignore", encoding="utf-8")
            result = frame_list(str(folder), limit=2)

        self.assertEqual([frame["name"] for frame in result["frames"]], ["frame1.PNG", "frame2.png"])
        self.assertEqual(result["frames"][0]["width"], 10)
        self.assertEqual(result["frames"][0]["height"], 30)
        self.assertEqual(result["count"], 3)
        self.assertEqual(result["discovered"], 4)
        self.assertEqual(result["invalid_count"], 1)
        self.assertTrue(result["truncated"])
        self.assertEqual(result["returned"], 2)

    def test_align_canvas_has_visual_anchor_foot_timeline_range_and_fps(self) -> None:
        visual = self.read("qml/yesko/visuals/AlignCanvas.qml")
        for token in (
            "width: 24", "height: 32", 'Accessible.name: "Vertical anchor"',
            "width: 32", "height: 24", 'Accessible.name: "Foot line"',
            "width: 2", "height: 2", "ShiftModifier ? 10 : 1",
            'Accessible.name: "Range start"', 'Accessible.name: "Range end"',
            "Math.max(normalizedRangeStart", "Math.min(normalizedRangeEnd",
            "fpsOptions: [8, 12, 24, 30, 60]", 'text: "Preview FPS"',
            "Image.PreserveAspectFit", "model: [-2, -1, 1]",
        ):
            self.assertIn(token, visual)

    def test_range_cannot_cross_and_current_frame_is_preserved(self) -> None:
        visual = self.read("qml/yesko/visuals/AlignCanvas.qml")
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        for token in (
            "Math.min(normalizedRangeEnd, value)",
            "Math.max(normalizedRangeStart, value)",
            "currentIndexRequested(next - 1)",
            "currentFrameIndex = Math.max(rangeStartValue - 1, Math.min(rangeEndValue - 1, currentFrameIndex))",
        ):
            self.assertIn(token, visual + page)

    def test_advanced_exact_fields_and_no_invented_output_control(self) -> None:
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        for token in (
            'title: "Exact alignment values"', 'text: "Anchor X"', 'text: "Foot line"',
            'text: "Raw range"', 'text: "Custom FPS"', 'text: "Jump preset"',
            "anchor_x: String(anchorXValue)", "foot_line: String(footLineValue)",
            "range: rangeStartValue + \":\" + rangeEndValue", "fps: String(fpsValue)",
            "does not expose a safe --output option",
        ):
            self.assertIn(token, page)
        self.assertNotIn('backend.setFormValue("align", "output"', page)
        self.assertNotIn('output:', page)

    def test_frame_loading_is_backend_driven_persistent_and_honest(self) -> None:
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        backend = self.read("qml/yesko/Backend.qml")
        core = self.read("src/yesko_control/core.py")
        for token in (
            'backend.runAction("tools", "frame_list", { source: cleaned }, "tools")',
            'backend.setFormValue("align", "source", cleaned)',
            'if (completed.action === "frame_list")',
            "frameListTruncated = result.truncated === true",
            'frameLoadError = "No readable PNG frames were found in this folder."',
            'module == "tools" and name == "frame_list"',
        ):
            self.assertIn(token, page + backend + core)

    def test_launcher_actions_are_disabled_when_unavailable_and_backend_validates(self) -> None:
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        dock = self.read("qml/yesko/visuals/LauncherDock.qml")
        core = self.read("src/yesko_control/core.py")
        self.assertIn("enabled: tile.available && !root.busy", dock)
        self.assertIn("if (tile.enabled)", dock)
        self.assertIn('name.startswith("ai_")', core)
        self.assertIn('cli not in {"codex", "claude", "gemini"}', core)
        self.assertIn('no supported terminal is available', core)
        self.assertIn("installed.codex === true && installed.terminal === true", page)

    def test_accessibility_reduced_motion_and_hidden_page_contract(self) -> None:
        page = self.read("qml/yesko/pages/ToolsPage.qml")
        dock = self.read("qml/yesko/visuals/LauncherDock.qml")
        canvas = self.read("qml/yesko/visuals/AlignCanvas.qml")
        combined = page + dock + canvas
        for token in (
            "Accessible.role: Accessible.Button", "Accessible.role: Accessible.Slider",
            "Keys.onPressed", "activeFocusOnTab", "reducedMotion: MotionTokens.reducedMotion",
            "pageActive: root.visible",
        ):
            self.assertIn(token, combined)
        self.assertIn("root.reducedMotion", dock)


if __name__ == "__main__":
    unittest.main()
