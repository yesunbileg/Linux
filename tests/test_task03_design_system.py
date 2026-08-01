from __future__ import annotations

import math
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DESIGN = ROOT / "qml" / "yesko" / "design"


def relative_luminance(hex_colour: str) -> float:
    value = hex_colour.lstrip("#")
    channels = [int(value[index:index + 2], 16) / 255 for index in (0, 2, 4)]

    def linear(channel: float) -> float:
        return channel / 12.92 if channel <= 0.04045 else ((channel + 0.055) / 1.055) ** 2.4

    red, green, blue = map(linear, channels)
    return 0.2126 * red + 0.7152 * green + 0.0722 * blue


def contrast_ratio(first: str, second: str) -> float:
    a = relative_luminance(first)
    b = relative_luminance(second)
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


class Task03DesignSystemTests(unittest.TestCase):
    def read(self, name: str) -> str:
        return (DESIGN / name).read_text(encoding="utf-8")

    def test_design_singletons_and_preview_exist(self) -> None:
        for name in ("DesignMetrics.qml", "ThemeRoles.qml", "MotionTokens.qml", "DesignPreview.qml"):
            with self.subTest(name=name):
                self.assertTrue((DESIGN / name).is_file())
        for name in ("DesignMetrics.qml", "ThemeRoles.qml", "MotionTokens.qml"):
            self.assertIn("pragma Singleton", self.read(name))

    def test_exact_canvas_breakpoints_and_shell_metrics(self) -> None:
        metrics = self.read("DesignMetrics.qml")
        expected = {
            "minimumWindowWidth": 1024,
            "minimumWindowHeight": 680,
            "baseWidth": 1360,
            "baseHeight": 840,
            "maximumWindowWidth": 1680,
            "maximumWindowHeight": 980,
            "compactWindowWidth": 1180,
            "compactContentWidth": 880,
            "wideWindowWidth": 1536,
            "sidebarMinimumWidth": 220,
            "sidebarPreferredWidth": 248,
            "sidebarMaximumWidth": 280,
            "sidebarRailWidth": 80,
            "headerMinimumHeight": 56,
            "headerPreferredHeight": 64,
            "headerMaximumHeight": 72,
            "maximumContentWidth": 1240,
        }
        for name, value in expected.items():
            with self.subTest(metric=name):
                self.assertRegex(metrics, rf"property int {name}: {value}\b")
        self.assertIn("0.86, 1.14", metrics)
        self.assertIn("windowWidth / baseWidth", metrics)
        self.assertIn("windowHeight / baseHeight", metrics)

    def test_spacing_radius_type_icon_and_depth_tokens(self) -> None:
        metrics = self.read("DesignMetrics.qml")
        for value in (2, 4, 6, 8, 12, 16, 20, 24, 32, 40, 48):
            self.assertRegex(metrics, rf"space{value}: {value}\b")
        for value in (10, 14, 18, 24, 28):
            self.assertRegex(metrics, rf"radius\w+: {value}\b")
        for token in (
            "heroTextPreferred: 48", "pageTitleText: 28", "cardTitleText: 18",
            "bodyText: 14", "technicalText: 11", "iconSidebar: 24",
            "targetMinimum: 40", "targetPreferred: 44", "depthCardBlur: 18",
            "depthHeroBlur: 32", "depthFloatingBlur: 48", "hoverLiftMaximum: 2",
        ):
            self.assertIn(token, metrics)

    def test_motion_contract_and_reduced_motion(self) -> None:
        motion = self.read("MotionTokens.qml")
        for token in (
            "hoverMinimum: 90", "hoverMaximum: 120", "pressMinimum: 60",
            "pressMaximum: 80", "releaseMinimum: 120", "releaseMaximum: 160",
            "pagePreferred: 180", "pageReduced: 100", "pressedScale: 0.98",
            "pageOffset: 12", "hoverLift: 2", "dialogStartScale: 0.98",
        ):
            self.assertIn(token, motion)
        self.assertIn("property bool reducedMotion", motion)
        self.assertIn("return reducedMotion ? 0 : normalDistance", motion)
        pages = (ROOT / "qml/yesko/Pages.qml").read_text(encoding="utf-8")
        self.assertIn("MotionTokens.pagePreferred", pages)
        self.assertIn("MotionTokens.translation", pages)

    def test_theme_roles_bind_caelestia_and_fallback_contrast(self) -> None:
        theme = self.read("ThemeRoles.qml")
        for role in (
            "Colours.palette.m3primary", "Colours.palette.m3error",
            "Colours.palette.m3onSurface", "Colours.tPalette.m3surfaceContainerHigh",
        ):
            self.assertIn(role, theme)
        combinations = (
            ("#5FD39A", "#121318"),
            ("#FFC857", "#121318"),
            ("#167A4B", "#FFFFFF"),
            ("#8A5A00", "#FFFFFF"),
        )
        for foreground, background in combinations:
            with self.subTest(foreground=foreground, background=background):
                self.assertGreaterEqual(contrast_ratio(foreground, background), 4.5)

    def test_shell_consumes_foundation_tokens(self) -> None:
        control = (ROOT / "qml/yesko/ControlCenter.qml").read_text(encoding="utf-8")
        window = (ROOT / "qml/yesko/YeskoWindow.qml").read_text(encoding="utf-8")
        self.assertIn("DesignMetrics.sidebarWidthFor", control)
        self.assertIn("DesignMetrics.minimumWindowWidth", window)
        self.assertIn("DesignMetrics.minimumWindowHeight", window)

    def test_preview_covers_required_modes(self) -> None:
        preview = self.read("DesignPreview.qml")
        for label in ("Compact", "Preferred", "Wide", "Dark semantic fallback", "Light semantic fallback"):
            self.assertIn(label, preview)
        self.assertIn("DesignMetrics.scaleFor", preview)
        self.assertIn("ThemeRoles", preview)


if __name__ == "__main__":
    unittest.main()
