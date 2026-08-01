from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import battery_status


class Task09PowerPageTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def test_registry_uses_dedicated_power_page(self) -> None:
        registry = self.read("qml/yesko/PageCompRegistry.qml")
        self.assertIn("Component { PowerPage {} }", registry)
        self.assertNotIn('pageTitle: "Power"', registry)

    def test_power_layout_matches_7_5_blueprint(self) -> None:
        page = self.read("qml/yesko/pages/PowerPage.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 7",
            "Layout.columnSpan: root.compact ? 1 : 5",
            "Layout.minimumHeight: 440",
            "DesignMetrics.responsiveValue(440, 540, 620",
            "DesignMetrics.responsiveValue(500, 620, 720",
        ):
            self.assertIn(token, page)

    def test_battery_geometry_and_exact_fill_formula(self) -> None:
        hero = self.read("qml/yesko/visuals/BatteryHero.qml")
        for token in (
            "DesignMetrics.clamp(260 * geometryScale, 210, 310)",
            "DesignMetrics.clamp(410 * geometryScale, 330, 490)",
            "DesignMetrics.clamp(460 * geometryScale, 370, 540)",
            "DesignMetrics.clamp(18 * geometryScale, 14, 22)",
            "18 * batteryWidth / 260",
            "24 * batteryHeight / 410",
            "20 * batteryHeight / 410",
            "usableFillHeight * clampedCapacity / 100",
            'text: root.capacityKnown ? Math.round(root.capacity) + "%" : "—%"',
        ):
            self.assertIn(token, hero)

    def test_ring_targets_modes_and_interaction_motion(self) -> None:
        hero = self.read("qml/yesko/visuals/BatteryHero.qml")
        for token in (
            '{ id: "safe", label: "80", icon: "shield", angle: 210 }',
            '{ id: "auto", label: "Auto", icon: "sync", angle: 270 }',
            '{ id: "full", label: "100", icon: "battery_full", angle: 330 }',
            "radialLift: hover.hovered && enabled ? 2 : 0",
            "root.height / 2 - Math.sin(angleRadians) * orbitRadius",
            "root.radians(360 - startDegrees)",
            "MotionTokens.pressedScale",
            "selected ? 1.04 : 1",
            'text: "Preview"',
            "Accessible.role: Accessible.RadioButton",
        ):
            self.assertIn(token, hero)

    def test_power_svg_layers_exist_and_are_layered(self) -> None:
        names = [
            "power_battery_shadow",
            "power_battery_shell_back",
            "power_battery_inner_mask",
            "power_battery_shell_front",
            "power_battery_glass_highlight",
            "power_battery_terminal",
            "power_battery_shield",
            "power_battery_lightning",
            "power_ring_ticks",
            "power_ring_arrow_forward",
            "power_ring_arrow_return",
        ]
        hero = self.read("qml/yesko/visuals/BatteryHero.qml")
        metadata = json.loads(self.read("qml/yesko/assets/asset-metadata.json"))
        metadata_names = {item["name"] for item in metadata["assets"]}
        for name in names:
            path = ROOT / "qml/yesko/assets/svg/power" / f"{name}.svg"
            self.assertTrue(path.is_file(), name)
            svg = path.read_text(encoding="utf-8")
            self.assertIn("viewBox=", svg)
            self.assertNotIn("<text", svg.lower())
            self.assertNotIn("<image", svg.lower())
            if name != "power_battery_inner_mask":
                self.assertIn(name, hero)
            self.assertIn(name, metadata_names)

    def test_charging_particles_are_conditional_and_reduced_motion_safe(self) -> None:
        hero = self.read("qml/yesko/visuals/BatteryHero.qml")
        for token in (
            "model: 10",
            "3 + index % 5",
            "1000 + index * 36",
            "index * 110",
            "pageActive && visible && charging && capacityKnown && !reducedMotion",
            "visible: root.particlesRunning",
        ):
            self.assertIn(token, hero)

    def test_safe_full_auto_visual_states_are_explicit(self) -> None:
        hero = self.read("qml/yesko/visuals/BatteryHero.qml")
        for token in (
            'root.mode === "safe"',
            'root.mode === "full"',
            'root.mode === "auto"',
            "ThemeRoles.warning",
            "power_battery_shield.svg",
            "power_ring_arrow_forward.svg",
            "power_ring_arrow_return.svg",
            "duration: 1400",
            "PauseAnimation { duration: 500 }",
            "PauseAnimation { duration: 800 }",
        ):
            self.assertIn(token, hero)

    def test_mode_change_uses_preview_confirmation_verification_and_revert(self) -> None:
        page = self.read("qml/yesko/pages/PowerPage.qml")
        for token in (
            "requestedMode = modeId",
            "pendingBaselineRequestId",
            'backend.requestConfirmation(',
            'false, "power"',
            "pendingVerification = true",
            "Number(cache.requestId ?? 0) <= pendingBaselineRequestId",
            "if (actualMode === requestedMode)",
            "The previous visual state was restored",
            "requestedMode = \"\"",
        ):
            self.assertIn(token, page)
        self.assertNotIn("mode = modeId", page)

    def test_power_page_has_exact_state_summary_advanced_timer_and_errors(self) -> None:
        page = self.read("qml/yesko/pages/PowerPage.qml")
        for token in (
            'return charge + " · " + state + " · " + modeText',
            'text: "State"',
            'text: "Threshold"',
            'text: "Mode"',
            'text: "Refreshed"',
            'title: "Advanced battery automation"',
            '"battery", "install_timer"',
            'title: "Battery mode was not confirmed"',
            'title: "Battery setting failed"',
        ):
            self.assertIn(token, page)

    def test_backend_normalizes_real_battery_mode(self) -> None:
        cases = [
            ("battery: 74%, Charging\nthresholds: start 75%, stop 80%", "safe", True),
            ("battery: 92%, Charging\nthresholds: start 95%, stop 100%\n100 mode: ON", "full", False),
            ("battery: 100%, Full\nthresholds: start 95%, stop 100%\nauto switch: armed", "auto", False),
            ("battery: ?%, unknown", "unknown", False),
        ]
        for output, expected_mode, protection in cases:
            with self.subTest(expected_mode=expected_mode):
                with patch("yesko_control.core._status_from_command", return_value={"ok": True, "output": output}):
                    result = battery_status()
                self.assertEqual(result["mode"], expected_mode)
                self.assertEqual(result["protection_active"], protection)

    def test_focus_from_home_targets_safe_mode(self) -> None:
        page = self.read("qml/yesko/pages/PowerPage.qml")
        self.assertIn('backend.requestedFocusControl === "safe-80" ? "safe"', page)
        self.assertIn("batteryVisual.focusMode(target)", page)
        self.assertIn('backend.clearPageFocus("power"', page)

    def test_unknown_loading_failure_and_success_states_exist(self) -> None:
        page = self.read("qml/yesko/pages/PowerPage.qml")
        hero = self.read("qml/yesko/visuals/BatteryHero.qml")
        for token in (
            "LoadingSkeleton",
            'title: "Battery status is unavailable"',
            'text: "Mode confirmed"',
            "successTimer",
            "verificationError",
        ):
            self.assertIn(token, page)
        self.assertIn('text: root.capacityKnown ? Math.round(root.capacity) + "%" : "—%"', hero)
        self.assertIn("visible: !root.capacityKnown", hero)


if __name__ == "__main__":
    unittest.main()
