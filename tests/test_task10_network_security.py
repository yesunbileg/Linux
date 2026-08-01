from __future__ import annotations

import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import CommandResult, _normalize_dns_status, _normalize_sudo_status


class Task10NetworkSecurityTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def test_registry_uses_dedicated_network_page_without_nine_rows(self) -> None:
        registry = self.read("qml/yesko/PageCompRegistry.qml")
        page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        self.assertIn("Component { NetworkSecurityPage {} }", registry)
        self.assertNotIn('pageTitle: "Network & Security"', registry)
        self.assertNotIn("ActionRow", page)

    def test_layout_and_exact_network_canvas_geometry(self) -> None:
        page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        visual = self.read("qml/yesko/visuals/NetworkShield.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 7",
            "Layout.columnSpan: root.compact ? 1 : 5",
            "Layout.minimumHeight: 360",
            "DesignMetrics.responsiveValue(360, 400, 440",
            "DesignMetrics.responsiveValue(500, 620, 720",
            "DesignMetrics.responsiveValue(310, 360, 420",
        ):
            self.assertIn(token, page)
        for token in (
            "96 * geometryScale",
            "160 * geometryScale",
            "190 * geometryScale",
            "108 * geometryScale",
            "width * 0.15",
            "width * 0.50",
            "width * 0.85",
            "height: 4",
            "1300 + index * 90",
            "7 + index % 3",
        ):
            self.assertIn(token, visual)

    def test_dns_state_visuals_and_context_sensitive_actions(self) -> None:
        visual = self.read("qml/yesko/visuals/NetworkShield.qml")
        page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        for token in (
            '"Protected"', '"DNS needs attention"', '"Managed DNS"', '"Standard DNS"', '"Checking"',
            "managedHealthy", "managedFailed", "standardDns", "packetEndX",
            "network_shield_check.svg", "network_shield_warning.svg",
        ):
            self.assertIn(token, visual)
        for token in (
            'visible: root.dns.managed === false',
            'visible: root.dns.managed === true',
            'visible: root.dns.managed === true && root.dns.rollback_available === true',
            'text: "Test DNS"', 'text: "Enable managed DNS"', 'text: "Disable managed DNS"',
            'text: "Restore previous DNS"',
        ):
            self.assertIn(token, page)

    def test_packets_pause_hidden_reduced_motion_and_stop_at_failed_shield(self) -> None:
        visual = self.read("qml/yesko/visuals/NetworkShield.qml")
        self.assertIn("pageActive && visible && !reducedMotion", visual)
        self.assertIn("managedFailed ? shieldCenterX", visual)
        self.assertIn("visible: root.packetsRunning", visual)
        self.assertIn("opacity: root.backendError || root.managedFailed ? 0.12", visual)

    def test_sudo_clock_geometry_labels_and_no_fake_remaining_time(self) -> None:
        clock = self.read("qml/yesko/visuals/SudoClock.qml")
        for token in (
            "DesignMetrics.clamp(Math.min(width, height - 68), 230, 320)",
            "84 * root.geometryScale",
            '{ id: "5", label: "5 min", angle: 180 }',
            '{ id: "15", label: "15 min", angle: 270 }',
            '{ id: "30", label: "30 min", angle: 0 }',
            '{ id: "default", label: "Default", angle: 90 }',
            'text: root.busy ? "Working…" : "Lock now"',
            "remainingReliable && remainingMinutes >= 0 && policyMinutes > 0",
            "visible: root.remainingKnown",
        ):
            self.assertIn(token, clock)

    def test_sudo_distinguishes_policy_and_cache(self) -> None:
        clock = self.read("qml/yesko/visuals/SudoClock.qml")
        page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        for token in (
            "policyMinutes", "policyDefault", "cacheActive", "remainingMinutes", "remainingReliable",
            'root.cacheActive === true ? "Sudo access active"',
            'root.cacheActive === false ? "Sudo locked"',
        ):
            self.assertIn(token, clock)
        self.assertIn("sudo.policy_minutes", page)
        self.assertIn("sudo.cache_active", page)
        self.assertIn("sudo.remaining_reliable", page)

    def test_network_svg_layers_are_valid_original_and_registered(self) -> None:
        names = [
            "network_globe_back", "network_globe_grid", "network_globe_glass",
            "network_shield_back", "network_shield_inner", "network_shield_front",
            "network_shield_check", "network_shield_warning",
            "network_computer_back", "network_computer_screen", "network_computer_glass",
            "network_lock_body", "network_lock_shackle", "network_clock_ticks", "network_clock_hand",
        ]
        metadata = json.loads(self.read("qml/yesko/assets/asset-metadata.json"))
        metadata_names = {entry["name"] for entry in metadata["assets"]}
        combined = self.read("qml/yesko/visuals/NetworkShield.qml") + self.read("qml/yesko/visuals/SudoClock.qml")
        for name in names:
            path = ROOT / "qml/yesko/assets/svg/network" / f"{name}.svg"
            self.assertTrue(path.is_file(), name)
            text = path.read_text(encoding="utf-8")
            self.assertIn("viewBox=", text)
            self.assertNotIn("<text", text.lower())
            self.assertNotIn("<image", text.lower())
            self.assertIn(name, metadata_names)
            self.assertIn(name, combined)

    def test_backend_normalizes_only_explicit_dns_fields(self) -> None:
        explicit = CommandResult(0, "Managed DNS: enabled\nHealth: pass\nProvider: Quad9\nRollback: available", "", 1)
        data = _normalize_dns_status(explicit)
        self.assertIs(data["managed"], True)
        self.assertIs(data["healthy"], True)
        self.assertEqual(data["provider"], "Quad9")
        self.assertIs(data["rollback_available"], True)
        self.assertEqual(data["summary"], "Protected")

        unknown = _normalize_dns_status(CommandResult(0, "Everything looks nice", "", 1))
        self.assertIsNone(unknown["managed"])
        self.assertIsNone(unknown["healthy"])
        self.assertEqual(unknown["summary"], "Checking")

        failed = _normalize_dns_status(CommandResult(2, "Managed DNS: enabled", "failed", 1))
        self.assertIs(failed["healthy"], False)
        self.assertEqual(failed["summary"], "DNS unavailable")

    def test_backend_normalizes_only_explicit_sudo_fields(self) -> None:
        explicit = CommandResult(0, "Timeout: 15 minutes\nCache: active\nRemaining: 7 minutes", "", 1)
        data = _normalize_sudo_status(explicit)
        self.assertEqual(data["policy_minutes"], 15)
        self.assertIs(data["policy_default"], False)
        self.assertIs(data["cache_active"], True)
        self.assertEqual(data["remaining_minutes"], 7)
        self.assertIs(data["remaining_reliable"], True)

        default = _normalize_sudo_status(CommandResult(0, "Policy: default\nSession: inactive", "", 1))
        self.assertIsNone(default["policy_minutes"])
        self.assertIs(default["policy_default"], True)
        self.assertIs(default["cache_active"], False)

        unknown = _normalize_sudo_status(CommandResult(0, "sudo-session ready", "", 1))
        self.assertIsNone(unknown["policy_minutes"])
        self.assertIsNone(unknown["policy_default"])
        self.assertIsNone(unknown["cache_active"])
        self.assertIs(unknown["remaining_reliable"], False)

    def test_dangerous_changes_use_contextual_confirmation_and_verification(self) -> None:
        page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        for token in (
            'backend.requestConfirmation(',
            'current + " → Managed DNS"',
            'current + " → Standard DNS"',
            'current + " → Previous saved DNS"',
            'sudoPolicyLabel + " → " + target',
            'false, "network"',
            "pendingBaselineRequestId",
            "pendingVerification = true",
            "verifyPendingMutation",
            "did not confirm the requested setting",
        ):
            self.assertIn(token, page)
        self.assertNotIn('runAction("network", "dns_on"', page)
        self.assertNotIn('runAction("network", "sudo_5"', page)

    def test_confirmation_dimensions_and_safe_cancel_contract(self) -> None:
        dialog = self.read("qml/yesko/components/ConfirmationDialog.qml")
        for token in (
            "DesignMetrics.responsiveValue(440, 540, 620",
            "Keys.onEscapePressed: root.backend.cancelConfirmation()",
            'TextButton { id: cancelButton; text: "Cancel"',
        ):
            self.assertIn(token, dialog)
        self.assertNotIn("onClicked: root.backend.confirmAction() }\n    Rectangle { anchors.fill", dialog)

    def test_home_focus_and_keyboard_accessibility(self) -> None:
        page = self.read("qml/yesko/pages/NetworkSecurityPage.qml")
        shield = self.read("qml/yesko/visuals/NetworkShield.qml")
        clock = self.read("qml/yesko/visuals/SudoClock.qml")
        self.assertIn('backend.requestedFocusControl === "dns-test"', page)
        self.assertIn("testDnsButton.forceActiveFocus()", page)
        self.assertIn("Accessible.role: Accessible.Button", shield)
        self.assertIn("Accessible.role: Accessible.RadioButton", clock)
        self.assertIn("Keys.onPressed", shield)
        self.assertIn("Keys.onPressed", clock)


if __name__ == "__main__":
    unittest.main()
