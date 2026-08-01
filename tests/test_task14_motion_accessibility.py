from __future__ import annotations

import os
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
import sys
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import ui_preferences


class Task14MotionAccessibilityTests(unittest.TestCase):
    def qml(self, relative: str) -> str:
        return (ROOT / relative).read_text(encoding="utf-8")

    def test_reduced_motion_preference_is_explicit_and_reliable(self) -> None:
        with patch.dict(os.environ, {"YESKO_REDUCED_MOTION": "1"}, clear=False):
            result = ui_preferences()
        self.assertTrue(result["reduced_motion"])
        self.assertEqual(result["source"], "YESKO_REDUCED_MOTION")
        self.assertTrue(result["reliable"])

        with patch.dict(os.environ, {"YESKO_REDUCED_MOTION": "0"}, clear=False):
            result = ui_preferences()
        self.assertFalse(result["reduced_motion"])
        self.assertEqual(result["motion_preference"], "full")

    def test_snapshot_connects_preference_to_motion_singleton(self) -> None:
        core = (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8")
        backend = self.qml("qml/yesko/Backend.qml")
        center = self.qml("qml/yesko/ControlCenter.qml")
        self.assertIn('"ui_preferences": ui_preferences()', core)
        self.assertIn("property bool reducedMotion", backend)
        self.assertIn("uiPreferences.reduced_motion === true", backend)
        self.assertIn("MotionTokens.reducedMotion = backend.reducedMotion === true", center)

    def test_modal_dialogs_trap_focus_and_restore_it(self) -> None:
        for name in ("AuthDialog.qml", "ConfirmationDialog.qml", "CloseTaskDialog.qml"):
            source = self.qml(f"qml/yesko/components/{name}")
            with self.subTest(dialog=name):
                self.assertIn("Keys.onTabPressed", source)
                self.assertIn("Keys.onBacktabPressed", source)
                self.assertIn("previousFocusItem", source)
                self.assertIn("forceActiveFocus", source)
                self.assertIn("Accessible.role: Accessible.Pane", source)
                self.assertIn("MotionTokens.dialogStartScale", source)

    def test_dangerous_dialogs_keep_safe_default_focus(self) -> None:
        confirmation = self.qml("qml/yesko/components/ConfirmationDialog.qml")
        close_task = self.qml("qml/yesko/components/CloseTaskDialog.qml")
        self.assertIn("Qt.callLater(cancelButton.forceActiveFocus)", confirmation)
        self.assertIn("keepButton.forceActiveFocus()", close_task)
        self.assertIn("Keys.onEscapePressed: root.cancelDialog()", close_task)
        self.assertNotIn("Keys.onEscapePressed: root.stopAndClose()", close_task)

    def test_all_main_pages_are_scrollable_and_responsive(self) -> None:
        pages = (
            "OverviewPage.qml", "InputPage.qml", "MediaPage.qml", "PowerPage.qml",
            "NetworkSecurityPage.qml", "UpdatesPage.qml", "ToolsPage.qml",
        )
        for page in pages:
            source = self.qml(f"qml/yesko/pages/{page}")
            with self.subTest(page=page):
                self.assertIn("readonly property bool compact", source)
                self.assertIn("Flickable", source)
                self.assertIn("root.compact ? 1 : 12", source)

    def test_interaction_targets_and_focus_are_not_tiny(self) -> None:
        metrics = self.qml("qml/yesko/design/DesignMetrics.qml")
        align = self.qml("qml/yesko/visuals/AlignCanvas.qml")
        self.assertIn("targetMinimum: 40", metrics)
        self.assertIn("targetPreferred: 44", metrics)
        self.assertGreaterEqual(align.count("width: DesignMetrics.targetPreferred"), 4)
        self.assertGreaterEqual(align.count("height: DesignMetrics.targetPreferred"), 4)
        for label in ("Vertical anchor", "Foot line", "Range start", "Range end"):
            self.assertIn(f'Accessible.name: "{label}"', align)

    def test_motion_contract_uses_no_large_press_or_bounce(self) -> None:
        motion = self.qml("qml/yesko/design/MotionTokens.qml")
        self.assertIn("pressedScale: 0.98", motion)
        self.assertIn("pageOffset: 12", motion)
        self.assertIn("pagePreferred: 180", motion)
        self.assertIn("dialogMinimum: 160", motion)
        self.assertNotIn("Easing.OutBounce", "\n".join(p.read_text(encoding="utf-8") for p in (ROOT / "qml/yesko").rglob("*.qml")))
        self.assertNotIn("Easing.OutElastic", "\n".join(p.read_text(encoding="utf-8") for p in (ROOT / "qml/yesko").rglob("*.qml")))

    def test_header_status_has_accessible_semantics(self) -> None:
        center = self.qml("qml/yesko/ControlCenter.qml")
        self.assertIn("Accessible.role: Accessible.Heading", center)
        self.assertIn("Accessible.role: Accessible.StaticText", center)


if __name__ == "__main__":
    unittest.main()
