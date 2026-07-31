from __future__ import annotations

import hashlib
import os
import subprocess
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
HOME = Path.home()


class IntegrationTests(unittest.TestCase):
    def test_terminal_yesko_fallback_is_unchanged(self) -> None:
        target = (HOME / ".local" / "bin" / "yesko").resolve()
        self.assertEqual(target, Path("/mnt/work/PROJECTS/TERMINAL-DASHBOARD/DASHBOARD/bin/yesko"))

    def test_installed_overlay_matches_project_source(self) -> None:
        source = ROOT / "qml" / "yesko"
        target = HOME / ".config" / "quickshell" / "caelestia" / "modules" / "yesko"
        source_files = sorted(path.relative_to(source) for path in source.rglob("*.qml"))
        target_files = sorted(path.relative_to(target) for path in target.rglob("*.qml"))
        self.assertEqual(source_files, target_files)
        for relative in source_files:
            self.assertEqual(hashlib.sha256((source / relative).read_bytes()).digest(),
                             hashlib.sha256((target / relative).read_bytes()).digest())

    def test_window_lifecycle_has_one_owner_and_no_poll_timer(self) -> None:
        factory = (ROOT / "qml" / "yesko" / "WindowFactory.qml").read_text(encoding="utf-8")
        backend = (ROOT / "qml" / "yesko" / "Backend.qml").read_text(encoding="utf-8")
        all_qml = "\n".join(path.read_text(encoding="utf-8") for path in (ROOT / "qml" / "yesko").rglob("*.qml"))
        self.assertIn("property var activeWindow: null", factory)
        self.assertIn("if (activeWindow)", factory)
        self.assertIn("Component.onDestruction", backend)
        self.assertNotIn("Timer {", all_qml)

    def test_password_ui_is_masked_cleared_and_not_argv_or_environment(self) -> None:
        dialog = (ROOT / "qml" / "yesko" / "components" / "AuthDialog.qml").read_text(encoding="utf-8")
        backend = (ROOT / "qml" / "yesko" / "Backend.qml").read_text(encoding="utf-8")
        self.assertIn("TextInput.Password", dialog)
        self.assertIn('password.text = ""', dialog)
        self.assertIn('taskProc.write(password + "\\n")', backend)
        self.assertIn('authProc.write(password + "\\n")', backend)
        self.assertNotIn("clipboard", dialog.lower() + backend.lower())
        self.assertNotIn("environment:", backend)

    def test_qml_lints(self) -> None:
        files = [str(path) for path in sorted((HOME / ".config" / "quickshell" / "caelestia" / "modules" / "yesko").rglob("*.qml"))]
        # Qt 6.10's qmllint returns 255 without diagnostics for directory modules
        # unless verbose mode initializes module tracing first.
        result = subprocess.run(["qmllint", "-v", "-I", str(HOME / ".config" / "quickshell" / "caelestia"), *files],
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_user_navigation_and_safety_contract(self) -> None:
        registry = (ROOT / "qml/yesko/PageRegistry.qml").read_text(encoding="utf-8")
        self.assertEqual(registry.count("{ label:"), 7)
        self.assertIn('label: "Input"', registry)
        self.assertIn('label: "Maintenance"', registry)
        tools = (ROOT / "qml/yesko/pages/ToolsPage.qml").read_text(encoding="utf-8")
        self.assertNotIn("Other checklist", tools)
        output = (ROOT / "qml/yesko/components/OutputCard.qml").read_text(encoding="utf-8")
        self.assertIn("Show technical details", output)
        backend = (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        self.assertIn("operationModule", backend)
        self.assertIn("operationStartedAt", backend)
        curve = (ROOT / "qml/yesko/components/PointerCurve.qml").read_text(encoding="utf-8")
        scroll = (ROOT / "qml/yesko/components/ScrollCurve.qml").read_text(encoding="utf-8")
        module_page = (ROOT / "qml/yesko/pages/ModulePage.qml").read_text(encoding="utf-8")
        self.assertIn("updateFromPoint", curve)
        self.assertIn("pointer_set", module_page)
        self.assertIn("onWheel", curve)
        self.assertIn("onWheel", scroll)
        self.assertIn("scroll_set", module_page)
        self.assertIn('scroll_factor: "0.30"', (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8"))


if __name__ == "__main__":
    unittest.main()
