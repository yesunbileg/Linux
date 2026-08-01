from __future__ import annotations

import unittest
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import CommandResult, _normalize_dns_status, _normalize_sudo_status, normalize_ui_payload


class Task15NormalizationTests(unittest.TestCase):
    def qml(self, relative: str) -> str:
        return (ROOT / relative).read_text(encoding="utf-8")

    def test_status_envelope_is_complete_and_idempotent(self) -> None:
        raw = {"ok": True, "module": "media", "action": "status", "state": "ready", "floating_visible": True, "updated_at": "2026-08-01T00:00:00+00:00"}
        payload = normalize_ui_payload(raw, request_id=12)
        for key in ("state", "data", "updatedAt", "requestId", "errorCode", "humanSummary", "technicalDetails"):
            self.assertIn(key, payload)
        self.assertEqual(payload["requestId"], 12)
        self.assertEqual(payload["data"]["floating_visible"], True)
        self.assertEqual(normalize_ui_payload(payload), payload)

    def test_action_errors_are_specific_and_preserve_technical_detail(self) -> None:
        battery = normalize_ui_payload({"ok": False, "module": "battery", "action": "safe", "state": "error", "error": "permission denied", "exit_code": 1})
        self.assertIn("previous confirmed mode", battery["humanSummary"])
        self.assertEqual(battery["technicalDetails"], "permission denied")
        self.assertEqual(battery["errorCode"], "1")

        download = normalize_ui_payload({"ok": False, "module": "downloads", "action": "download", "state": "error", "error": "network reset"})
        self.assertIn("partial file may remain", download["humanSummary"])

        snippet = normalize_ui_payload({"ok": False, "module": "hotkeys", "action": "snippet_save", "state": "error", "error": "write failed"})
        self.assertIn("unsaved text remains", snippet["humanSummary"])

    def test_nested_dns_and_sudo_use_same_envelope(self) -> None:
        dns = _normalize_dns_status(CommandResult(0, "Managed DNS: enabled\nHealth: pass\nProvider: Quad9", "", 1))
        sudo = _normalize_sudo_status(CommandResult(0, "Policy: 15 min\nSession: active\nRemaining: 7 min", "", 1))
        for payload in (dns, sudo):
            for key in ("data", "updatedAt", "requestId", "errorCode", "humanSummary", "technicalDetails"):
                self.assertIn(key, payload)
        self.assertEqual(dns["humanSummary"], "Protected")
        self.assertEqual(sudo["humanSummary"], "15 min policy")

    def test_cli_normalizes_actions_status_and_stream_events(self) -> None:
        cli = (ROOT / "src/yesko_control/cli.py").read_text(encoding="utf-8")
        self.assertIn("normalize_ui_payload(event)", cli)
        self.assertIn("payload = normalize_ui_payload(payload)", cli)
        self.assertIn("_print(normalize_ui_payload", cli)

    def test_qml_uses_normalized_summary_detail_and_error_code(self) -> None:
        backend = self.qml("qml/yesko/Backend.qml")
        for token in (
            "result.humanSummary", "result.technicalDetails", "result.errorCode",
            "boundedTechnicalLog", "maximumCharacters = 262144", "maximumLines = 2000",
        ):
            self.assertIn(token, backend)
        self.assertIn("operationSummary = event.humanSummary", backend)

    def test_pages_do_not_use_raw_status_output_as_primary_error(self) -> None:
        dedicated = (
            "InputPage.qml", "MediaPage.qml", "PowerPage.qml", "NetworkSecurityPage.qml",
        )
        for page in dedicated:
            source = self.qml(f"qml/yesko/pages/{page}")
            with self.subTest(page=page):
                self.assertIn("humanSummary", source)
        network = self.qml("qml/yesko/pages/NetworkSecurityPage.qml")
        self.assertNotIn("root.dns.output ??", network)
        self.assertNotIn("root.sudo.output ??", network)

    def test_legacy_output_card_explains_before_details(self) -> None:
        output = self.qml("qml/yesko/components/OutputCard.qml")
        self.assertIn("root.backend.operationSummary", output)
        self.assertIn("Show technical details", output)
        self.assertIn("root.detailsVisible", output)


if __name__ == "__main__":
    unittest.main()
