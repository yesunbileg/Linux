from __future__ import annotations

import json
import subprocess
import sys
import unittest
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ASSET_ROOT = ROOT / "qml/yesko/assets"
GROUPS = ("input", "power", "network", "maintenance", "tools")

EXPECTED = {
    "input": {
        "input_keyboard_deck_back", "input_keyboard_deck_surface",
        "input_keyboard_deck_highlight", "input_touchpad_frame",
    },
    "power": {
        "power_battery_shadow", "power_battery_shell_back", "power_battery_inner_mask",
        "power_battery_shell_front", "power_battery_glass_highlight", "power_battery_terminal",
        "power_battery_shield", "power_battery_lightning", "power_ring_ticks",
        "power_ring_arrow_forward", "power_ring_arrow_return",
    },
    "network": {
        "network_globe_back", "network_globe_grid", "network_globe_glass",
        "network_shield_back", "network_shield_inner", "network_shield_front",
        "network_shield_check", "network_shield_warning", "network_computer_back",
        "network_computer_screen", "network_computer_glass", "network_lock_body",
        "network_lock_shackle", "network_clock_ticks", "network_clock_hand",
    },
    "maintenance": {
        "maintenance_layer_back", "maintenance_layer_surface", "maintenance_layer_edge",
        "maintenance_layer_highlight", "maintenance_layer_check", "maintenance_layer_warning",
        "maintenance_layer_error", "maintenance_snapshot_card", "maintenance_tool_spark",
    },
    "tools": {"tools_syncthing", "tools_codex", "tools_claude", "tools_gemini"},
}


class Task13AssetTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def production_paths(self) -> list[Path]:
        return sorted(path for group in GROUPS for path in (ASSET_ROOT / "svg" / group).glob("*.svg"))

    def test_all_required_asset_groups_and_layers_exist(self) -> None:
        for group, expected in EXPECTED.items():
            actual = {path.stem for path in (ASSET_ROOT / "svg" / group).glob("*.svg")}
            self.assertEqual(actual, expected, group)
        self.assertEqual(len(self.production_paths()), 43)

    def test_every_production_svg_is_qt_safe_xml_with_viewbox(self) -> None:
        forbidden = {"filter", "image", "text", "foreignObject", "script", "video", "audio", "iframe"}
        for path in self.production_paths():
            raw = path.read_text(encoding="utf-8")
            root = ET.fromstring(raw)
            self.assertTrue(root.tag.endswith("svg"), path)
            self.assertIn("viewBox", root.attrib, path)
            values = [float(value) for value in root.attrib["viewBox"].replace(",", " ").split()]
            self.assertEqual(len(values), 4, path)
            self.assertGreater(values[2], 0, path)
            self.assertGreater(values[3], 0, path)
            for element in root.iter():
                self.assertNotIn(element.tag.rsplit("}", 1)[-1], forbidden, path)
                for value in element.attrib.values():
                    self.assertNotIn("data:", value.lower(), path)
                    self.assertNotIn("http://", value.lower().replace("http://www.w3.org/2000/svg", ""), path)
                    self.assertNotIn("https://", value.lower(), path)

    def test_metadata_is_complete_unique_and_points_to_canonical_assets(self) -> None:
        data = json.loads(self.read("qml/yesko/assets/asset-metadata.json"))
        records = data["assets"]
        names = [record["name"] for record in records]
        self.assertEqual(len(names), len(set(names)))
        production = {path.stem: path for path in self.production_paths()}
        for name, path in production.items():
            record = next(item for item in records if item["name"] == name)
            for field in ("source", "optimized", "origin", "license", "purpose"):
                self.assertTrue(str(record[field]).strip(), (name, field))
            self.assertEqual((ASSET_ROOT / record["source"]).resolve(), path.resolve())
            self.assertEqual((ASSET_ROOT / record["optimized"]).resolve(), path.resolve())

    def test_semantic_glyphs_are_theme_neutral_and_qml_supplies_state_colour(self) -> None:
        neutral = [
            "power/power_battery_shield.svg",
            "network/network_shield_check.svg", "network/network_shield_warning.svg",
            "maintenance/maintenance_layer_check.svg", "maintenance/maintenance_layer_warning.svg",
            "maintenance/maintenance_layer_error.svg",
        ]
        for relative in neutral:
            raw = (ASSET_ROOT / "svg" / relative).read_text(encoding="utf-8").upper()
            self.assertNotIn("#5FD39A", raw, relative)
            self.assertNotIn("#FFC857", raw, relative)
            self.assertNotIn("#EF6B73", raw, relative)
        power = self.read("qml/yesko/visuals/BatteryHero.qml")
        network = self.read("qml/yesko/visuals/NetworkShield.qml")
        maintenance = self.read("qml/yesko/visuals/MaintenanceStack.qml")
        self.assertIn("color: ThemeRoles.success", power)
        self.assertIn("color: root.stateColour", network)
        self.assertIn("color: layer.stateColour", maintenance)

    def test_all_production_layers_are_used_by_qml(self) -> None:
        qml = "\n".join(path.read_text(encoding="utf-8") for path in (ROOT / "qml/yesko").rglob("*.qml"))
        missing = [path.stem for path in self.production_paths() if path.stem not in qml]
        self.assertEqual(missing, [])
        self.assertIn("power_battery_inner_mask.svg", self.read("qml/yesko/visuals/BatteryHero.qml"))

    def test_asset_qa_config_has_all_scales_themes_and_page_sizes(self) -> None:
        data = json.loads(self.read("qml/yesko/assets/asset-qa.json"))
        self.assertEqual(data["scales"], [1.0, 1.25, 1.5, 2.0])
        self.assertEqual(data["themes"], ["dark", "light"])
        self.assertEqual(set(data["groups"]), set(GROUPS))
        for group in GROUPS:
            for mode in ("minimum", "preferred", "maximum"):
                self.assertEqual(len(data["groups"][group][mode]), 2)

    def test_asset_preview_covers_every_layer_theme_size_and_scale(self) -> None:
        preview = self.read("qml/yesko/design/AssetPreview.qml")
        for path in self.production_paths():
            self.assertIn(path.stem, preview)
        for token in (
            "property bool lightBackground", "property real previewScale", 'property string sizeMode: "preferred"',
            "[1.0, 1.25, 1.5, 2.0]", '"minimum"', '"preferred"', '"maximum"',
            '"Light canvas"', '"Dark canvas"', "Image.PreserveAspectFit", "mipmap: true",
        ):
            self.assertIn(token, preview)

    def test_pipeline_documents_canonical_policy_theme_and_validator(self) -> None:
        doc = self.read("qml/yesko/assets/ASSET_PIPELINE.md")
        for token in (
            "70% QML shapes", "25% layered SVG", "5% Blender",
            "Production canonical-file policy", "Theme-adaptive semantic glyphs",
            "python tools/validate_yesko_assets.py", "no `<image>` element", "no `<text>` element",
        ):
            self.assertIn(token, doc)

    def test_validator_passes_for_the_repository(self) -> None:
        result = subprocess.run(
            [sys.executable, str(ROOT / "tools/validate_yesko_assets.py"), "--json"],
            cwd=ROOT, capture_output=True, text=True, check=False,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        payload = json.loads(result.stdout)
        self.assertTrue(payload["ok"])
        self.assertEqual(payload["assets"], 43)
        self.assertEqual(payload["groups"], list(GROUPS))

    def test_no_flattened_live_state_raster_assets_are_shipped(self) -> None:
        live_rasters = [
            path for path in (ASSET_ROOT / "svg").rglob("*")
            if path.is_file() and path.suffix.lower() in {".png", ".jpg", ".jpeg", ".webp"}
        ]
        self.assertEqual(live_rasters, [])
        for visual in ("CoreOrb.qml", "BatteryHero.qml", "NetworkShield.qml", "MaintenanceStack.qml"):
            text = self.read("qml/yesko/visuals/" + visual)
            self.assertNotRegex(text, r'assets/.+\.(?:png|jpg|jpeg|webp)')


if __name__ == "__main__":
    unittest.main()
