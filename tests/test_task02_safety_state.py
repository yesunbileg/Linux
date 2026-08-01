from __future__ import annotations

import itertools
import tempfile
import unittest
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import is_valid_http_url, normalize_download_extras, task_command


class Task02SafetyStateTests(unittest.TestCase):
    def qml(self, relative: str) -> str:
        return (ROOT / relative).read_text(encoding="utf-8")

    def test_url_validation_contract(self) -> None:
        valid = (
            "https://example.test/video",
            "http://localhost:8080/path",
            "https://youtu.be/abc123?x=1",
        )
        invalid = (
            "",
            "https://example.test",
            "https://example.test/",
            "ftp://example.test/video",
            "https://exa mple.test/video",
            "$(touch /tmp/nope)",
        )
        for value in valid:
            with self.subTest(valid=value):
                self.assertTrue(is_valid_http_url(value))
        for value in invalid:
            with self.subTest(invalid=value):
                self.assertFalse(is_valid_http_url(value))

        backend_qml = self.qml("qml/yesko/Backend.qml")
        media_qml = self.qml("qml/yesko/pages/MediaPage.qml")
        self.assertIn("function isValidHttpUrl", backend_qml)
        self.assertIn("backend.isValidHttpUrl(downloadUrl)", media_qml)
        self.assertNotIn("/^https?", media_qml)

    def test_all_eight_download_extra_combinations(self) -> None:
        names = ("subs", "thumbnail", "cover")
        expected_values: set[str] = set()
        with tempfile.TemporaryDirectory() as output:
            for flags in itertools.product((False, True), repeat=3):
                selected = [name for name, enabled in zip(names, flags) if enabled]
                raw = ",".join(selected) if selected else "none"
                canonical = normalize_download_extras(raw)
                expected_values.add(canonical)
                command = task_command(
                    "downloads",
                    "download",
                    {"url": "https://example.test/video", "output": output, "extras": raw},
                )
                index = command.index("--extras")
                self.assertEqual(command[index + 1], canonical)
        self.assertEqual(len(expected_values), 8)
        self.assertEqual(normalize_download_extras("cover-thumbnail-subs"), "subs,thumbnail,cover")
        self.assertEqual(normalize_download_extras("thumbnail-subs"), "subs,thumbnail")

    def test_close_paths_use_single_guard_and_escape_is_safe(self) -> None:
        factory = self.qml("qml/yesko/WindowFactory.qml")
        window = self.qml("qml/yesko/YeskoWindow.qml")
        center = self.qml("qml/yesko/ControlCenter.qml")
        dialog = self.qml("qml/yesko/components/CloseTaskDialog.qml")
        integration = self.qml("qml/yesko/YeskoIntegration.qml")

        self.assertIn("activeWindow.requestClose()", factory)
        self.assertIn("function forceClose", factory)
        self.assertIn("function requestClose(): void { control.requestClose(); }", window)
        self.assertIn("onClicked: root.requestClose()", center)
        self.assertIn("Keys.onEscapePressed: root.cancelDialog()", dialog)
        self.assertNotIn("Keys.onEscapePressed: root.stopAndClose()", dialog)
        self.assertIn("keepButton.forceActiveFocus()", dialog)
        self.assertIn("WindowFactory.toggle()", integration)
        self.assertIn("WindowFactory.close()", integration)
        self.assertNotIn("function close(): void {\n        if (activeWindow)\n            activeWindow.destroy()", factory)

    def test_progress_is_truthful_and_stage_based(self) -> None:
        backend = self.qml("qml/yesko/Backend.qml")
        center = self.qml("qml/yesko/ControlCenter.qml")
        updates = self.qml("qml/yesko/pages/UpdatesPage.qml")
        self.assertIn("operationProgressReliable", backend)
        self.assertIn("operationStepIndex", backend)
        self.assertIn("operationStepCount", backend)
        self.assertNotIn("authentication: 8", backend)
        self.assertNotIn("snapshot: 20", backend)
        self.assertIn("operationProgressReliable ?", center)
        self.assertIn('"Step " + root.backend.operationStepIndex + " of " + root.backend.operationStepCount', self.qml("qml/yesko/components/OutputCard.qml"))
        self.assertIn("operationAction === \"run\"", updates)

    def test_diagnostics_has_owner_page_and_history(self) -> None:
        backend = self.qml("qml/yesko/Backend.qml")
        output = self.qml("qml/yesko/components/OutputCard.qml")
        maintenance = self.qml("qml/yesko/pages/UpdatesPage.qml")
        self.assertIn('health: "maintenance"', backend)
        self.assertIn("operationOwnerPage", backend)
        self.assertIn("operationHistory", backend)
        self.assertIn("lastOperationOwnerPage", backend)
        self.assertIn('ownerPage: "maintenance"', maintenance)
        self.assertIn("shownOwner", output)

    def test_pages_are_lazily_cached_not_destroyed_on_navigation(self) -> None:
        pages = self.qml("qml/yesko/Pages.qml")
        self.assertIn("property var pageCache", pages)
        self.assertIn("function ensurePage", pages)
        self.assertIn("function showPage", pages)
        self.assertNotIn("if (currentItem)\n            currentItem.destroy()", pages)
        self.assertIn("incubator.object.visible = false", pages)
        self.assertIn("Component.onDestruction", pages)

    def test_status_cache_has_request_ids(self) -> None:
        backend = self.qml("qml/yesko/Backend.qml")
        self.assertIn("statusCache", backend)
        self.assertIn("latestStatusRequestIds", backend)
        self.assertIn("activeStatusRequestId", backend)
        self.assertIn("pendingStatusRequestId", backend)
        self.assertIn("statusQueue", backend)
        self.assertIn("filter(entry => entry.module !== moduleName)", backend)
        self.assertIn("!== requestId", backend)

    def test_global_conflict_guard_remains(self) -> None:
        backend = self.qml("qml/yesko/Backend.qml")
        self.assertIn("function canStart(): bool { return !busy; }", backend)
        self.assertIn("if (!canStart())", backend)


if __name__ == "__main__":
    unittest.main()
