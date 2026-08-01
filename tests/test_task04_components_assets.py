from __future__ import annotations

import json
import unittest
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]
COMPONENTS = ROOT / "qml" / "yesko" / "components"
ASSETS = ROOT / "qml" / "yesko" / "assets"


class Task04ComponentsAssetsTests(unittest.TestCase):
    required_components = (
        "GlassPanel.qml", "HeroStage.qml", "VisualActionButton.qml", "VisualIconButton.qml",
        "FocusRing.qml", "StatusBadge.qml", "StatusNode.qml", "GaugeArc.qml",
        "OrbitSelector.qml", "ModeTile.qml", "TaskPill.qml", "TaskDrawer.qml",
        "InlineMessage.qml", "EmptyState.qml", "LoadingSkeleton.qml", "ConfirmSheet.qml",
        "AuthSheet.qml", "CommandPalette.qml", "AdvancedDrawer.qml", "Tooltip.qml",
        "ResponsiveGrid.qml",
    )

    def read(self, name: str) -> str:
        return (COMPONENTS / name).read_text(encoding="utf-8")

    def test_required_shared_components_exist(self) -> None:
        for name in self.required_components:
            with self.subTest(name=name):
                self.assertTrue((COMPONENTS / name).is_file())

    def test_action_controls_have_full_state_motion_contract(self) -> None:
        action = self.read("VisualActionButton.qml")
        for token in (
            "visualState", "loading", "success", "warning", "error", "enabled",
            "MotionTokens.pressedScale", "MotionTokens.pressPreferred",
            "MotionTokens.releasePreferred", "MotionTokens.hoverPreferred",
        ):
            self.assertIn(token, action)
        self.assertIn("Accessible.role: Accessible.Button", action)
        self.assertIn("activeFocusOnTab", action)
        self.assertIn("Keys.onPressed", action)
        self.assertIn("TapHandler", action)
        self.assertIn("HoverHandler", action)
        self.assertNotIn("0.8", action)

    def test_interactive_components_have_keyboard_and_accessibility(self) -> None:
        interactive = (
            "VisualActionButton.qml", "VisualIconButton.qml", "StatusNode.qml", "ModeTile.qml",
            "TaskPill.qml", "CommandPalette.qml", "ConfirmSheet.qml", "AuthSheet.qml",
            "AdvancedDrawer.qml",
        )
        for name in interactive:
            source = self.read(name)
            with self.subTest(name=name):
                self.assertIn("Accessible.", source)
                self.assertTrue("Keys." in source or "VisualActionButton" in source)

    def test_generic_components_do_not_embed_yesko_backend_actions(self) -> None:
        forbidden = ("runAction(", "runTask(", "requestAuth(", "requestConfirmation(", "battery/", "network/")
        for name in self.required_components:
            source = self.read(name)
            for token in forbidden:
                with self.subTest(name=name, token=token):
                    self.assertNotIn(token, source)

    def test_svg_pipeline_metadata_and_structure(self) -> None:
        metadata = json.loads((ASSETS / "asset-metadata.json").read_text(encoding="utf-8"))
        self.assertEqual(metadata["policy"]["qml_dynamic_ratio"], 0.70)
        self.assertEqual(metadata["policy"]["svg_static_ratio"], 0.25)
        self.assertEqual(metadata["policy"]["reference_ratio"], 0.05)
        self.assertFalse(metadata["policy"]["embedded_raster_allowed"])

        svgs = sorted((ASSETS / "svg").rglob("*.svg"))
        self.assertGreaterEqual(len(svgs), 2)
        for path in svgs:
            with self.subTest(path=path):
                root = ET.parse(path).getroot()
                self.assertIn("viewBox", root.attrib)
                source = path.read_text(encoding="utf-8")
                self.assertNotIn("<image", source)
                self.assertNotIn("<text", source)
                self.assertNotIn("data:image", source)

    def test_preview_covers_states_sizes_and_reduced_motion(self) -> None:
        preview = (ROOT / "qml/yesko/design/ComponentPreview.qml").read_text(encoding="utf-8")
        asset_preview = (ROOT / "qml/yesko/design/AssetPreview.qml").read_text(encoding="utf-8")
        for label in ("Primary", "Loading", "Success", "Warning", "Error", "Disabled", "Minimum / 1×", "Preferred / 1.5×", "Maximum / 2×"):
            self.assertIn(label, preview + asset_preview)
        self.assertIn("reducedMotion", preview)
        self.assertIn("GaugeArc", preview)
        self.assertIn("layer_template.svg", asset_preview)
        self.assertIn("#121318", asset_preview)
        self.assertIn("#FFFFFF", asset_preview)

    def test_asset_documentation_exists(self) -> None:
        self.assertTrue((ASSETS / "ASSET_PIPELINE.md").is_file())
        self.assertTrue((ROOT / "docs/yesko-ui/SHARED_COMPONENTS.md").is_file())


if __name__ == "__main__":
    unittest.main()
