from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class Task06HomePageTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def test_home_uses_final_responsive_7_5_layout(self) -> None:
        home = self.read("qml/yesko/pages/OverviewPage.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 7",
            "Layout.columnSpan: root.compact ? 1 : 5",
            "DesignMetrics.responsiveValue(410, 520, 600",
            "Layout.minimumWidth: root.compact ? 0 : 340",
            "Layout.maximumWidth: root.compact ? 16777215 : 400",
        ):
            self.assertIn(token, home)
        self.assertIn("Flickable", home)
        self.assertIn("ScrollBar.vertical", home)

    def test_core_orb_geometry_and_six_nodes_match_blueprint(self) -> None:
        orb = self.read("qml/yesko/visuals/CoreOrb.qml")
        home = self.read("qml/yesko/pages/OverviewPage.qml")
        for token in (
            "DesignMetrics.responsiveValue(176, 220, 260",
            "DesignMetrics.responsiveValue(54, 64, 72",
            "DesignMetrics.responsiveValue(168, 205, 238",
            "lineWidth = 2",
            "0.70", "0.62", "0.22",
        ):
            self.assertIn(token, orb)
        for page_id, angle in (
            ("input", -150), ("media", -90), ("power", -30),
            ("network", 30), ("maintenance", 90), ("tools", 150),
        ):
            self.assertIn(f'pageId: "{page_id}"', home)
            self.assertIn(f"angle: {angle}", home)
        self.assertEqual(home.count("pageIndex:"), 6 + 4)  # nodes plus four quick-focus records

    def test_home_never_treats_unknown_status_as_success(self) -> None:
        home = self.read("qml/yesko/pages/OverviewPage.qml")
        self.assertIn('if (!known(moduleName))\n            return "neutral";', home)
        self.assertIn('knownModuleCount === moduleVisuals.length ? "healthy"\n                                            : "loading"', home)

    def test_attention_is_real_and_routes_to_relevant_control(self) -> None:
        home = self.read("qml/yesko/pages/OverviewPage.qml")
        backend = self.read("qml/yesko/Backend.qml")
        media_page = self.read("qml/yesko/pages/MediaPage.qml")
        power_page = self.read("qml/yesko/pages/PowerPage.qml")
        network_page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        for token in (
            "batteryNeedsAttention", "networkNeedsAttention",
            'controlId: "safe-80"', 'controlId: "dns-test"',
            "Nothing needs attention", "backend.requestPageFocus(pageId, controlId)",
        ):
            self.assertIn(token, home)
        self.assertIn("property string requestedFocusPage", backend)
        self.assertIn("property string requestedFocusControl", backend)
        self.assertIn("function consumeRequestedFocus", media_page)
        self.assertIn('backend.requestedFocusControl === "download-url"', media_page)
        self.assertIn("function consumeRequestedFocus", power_page)
        self.assertIn('backend.requestedFocusControl === "safe-80"', power_page)
        self.assertIn("function consumeRequestedFocus", network_page)
        self.assertIn('backend.requestedFocusControl === "dns-test"', network_page)

    def test_quick_actions_use_real_safe_flows(self) -> None:
        home = self.read("qml/yesko/pages/OverviewPage.qml")
        for label in ("Safe 80%", "Lock sudo", "Show lyrics", "New download"):
            self.assertIn(f'text: "{label}"', home)
        self.assertIn('requestConfirmation("battery", "safe"', home)
        self.assertIn('runAction("network", "sudo_lock"', home)
        self.assertIn('runAction("media", "show"', home)
        self.assertIn('root.navigate(2, "media", "download-url")', home)
        self.assertNotIn('onClicked: root.backend.runAction("battery", "safe"', home)

    def test_core_states_motion_and_reduced_motion_are_truthful(self) -> None:
        orb = self.read("qml/yesko/visuals/CoreOrb.qml")
        for token in (
            'overallState === "healthy" ? "All good"',
            'overallState === "warning" ? attentionCount + " need attention"',
            'overallState === "error" ? "Action needed"',
            ': "Checking"',
            "duration: 1800", "to: 1.015",
            "root.overallState === \"healthy\" && !root.reducedMotion",
            "indeterminate: root.overallState === \"loading\"",
        ):
            self.assertIn(token, orb)
        self.assertNotIn("ctx.reset()", orb)
        self.assertIn("ctx.clearRect(0, 0, width, height)", orb)

    def test_nodes_are_mouse_keyboard_and_screen_reader_accessible(self) -> None:
        node = self.read("qml/yesko/components/StatusNode.qml")
        for token in (
            "Accessible.role: Accessible.Button",
            "Accessible.name: label",
            "Accessible.description: status",
            "activeFocusOnTab",
            "Keys.onPressed",
            "TapHandler",
            "HoverHandler",
            "Tooltip",
        ):
            self.assertIn(token, node)

    def test_home_replaces_old_status_row_dashboard(self) -> None:
        home = self.read("qml/yesko/pages/OverviewPage.qml")
        for forbidden in (
            "Refresh policy", "Background polling", "Terminal fallback",
            "InfoRow", "ActionRow", "SectionHeader",
        ):
            self.assertNotIn(forbidden, home)
        self.assertIn("Last backup", home)
        self.assertIn("Integration", home)
        self.assertNotIn("snapshot_path", home)
        self.assertNotIn("backup_path", home)


if __name__ == "__main__":
    unittest.main()
