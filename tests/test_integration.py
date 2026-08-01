from __future__ import annotations

import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
HOME = Path.home()


class IntegrationTests(unittest.TestCase):
    def test_terminal_yesko_fallback_is_unchanged(self) -> None:
        expected = Path("/mnt/work/PROJECTS/TERMINAL-DASHBOARD/DASHBOARD/bin/yesko")
        launcher = HOME / ".local" / "bin" / "yesko"
        if not expected.exists() or not launcher.exists():
            self.skipTest("User terminal fallback path is not installed in this test environment")
        self.assertEqual(launcher.resolve(), expected)

    def test_installed_overlay_matches_project_source(self) -> None:
        source = ROOT / "qml" / "yesko"
        target = HOME / ".config" / "quickshell" / "caelestia" / "modules" / "yesko"
        if not target.is_dir():
            self.skipTest("User Caelestia overlay is not installed in this test environment")
        source_files = sorted(path.relative_to(source) for path in source.rglob("*.qml"))
        target_files = sorted(path.relative_to(target) for path in target.rglob("*.qml"))
        self.assertEqual(source_files, target_files)
        for relative in source_files:
            source_text = (source / relative).read_text(encoding="utf-8")
            target_text = (target / relative).read_text(encoding="utf-8")
            self.assertEqual(source_text, target_text, str(relative))

    def test_window_lifecycle_has_one_owner_and_no_poll_timer(self) -> None:
        factory = (ROOT / "qml" / "yesko" / "WindowFactory.qml").read_text(encoding="utf-8")
        backend = (ROOT / "qml" / "yesko" / "Backend.qml").read_text(encoding="utf-8")
        self.assertIn("property var activeWindow: null", factory)
        self.assertIn("if (activeWindow)", factory)
        self.assertIn("Component.onDestruction", backend)
        self.assertNotIn("repeat: true", backend)
        self.assertNotIn("running: true", backend)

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
        qmllint = shutil.which("qmllint")
        overlay_root = HOME / ".config" / "quickshell" / "caelestia"
        installed = overlay_root / "modules" / "yesko"
        if qmllint is None:
            self.skipTest("qmllint is not installed in this test environment")
        if not installed.is_dir():
            self.skipTest("User Caelestia overlay is not installed in this test environment")
        files = [str(path) for path in sorted(installed.rglob("*.qml"))]
        result = subprocess.run([qmllint, "-v", "-I", str(overlay_root), *files],
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_user_navigation_and_safety_contract(self) -> None:
        registry = (ROOT / "qml/yesko/PageRegistry.qml").read_text(encoding="utf-8")
        self.assertEqual(registry.count("label:"), 7)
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
        input_page = (ROOT / "qml/yesko/pages/ModulePage.qml").read_text(encoding="utf-8")
        self.assertIn("updateFromPoint", curve)
        self.assertIn("pointer_set", input_page)
        self.assertIn("onWheel", curve)
        self.assertIn("onWheel", scroll)
        self.assertIn("scroll_set", input_page)
        self.assertIn('scroll_factor: "0.30"', (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8"))

    def test_media_page_reskins_wallpaper_and_style_components(self) -> None:
        registry = (ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        media = (ROOT / "qml/yesko/pages/MediaPage.qml").read_text(encoding="utf-8")
        backend = (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        self.assertIn("Component { MediaPage {} }", registry)
        self.assertIn("StyledClippingRect", media)
        self.assertIn("SplitButton", media)
        self.assertGreaterEqual(media.count("ToggleRow"), 4)
        self.assertIn('activeText: "Video"', media)
        self.assertIn('activeText: "Audio"', media)
        self.assertIn('fallbackText: "Advanced"', media)
        self.assertIn("operationProgressReliable", backend)
        self.assertIn("downloadProbeData", backend)

    def test_pagebase_root_children_follow_single_visual_host_contract(self) -> None:
        registry = (ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        page_names = re.findall(r"Component\s*\{\s*([A-Za-z0-9_]+)\s*\{", registry)
        self.assertEqual(len(page_names), 7)
        invalid = {"Timer", "Connections", "FolderDialog", "Component", "QtObject", "Instantiator",
                   "ListModel", "Action", "Shortcut", "Process", "FileDialog"}
        for page_name in page_names:
            path = ROOT / "qml/yesko/pages" / f"{page_name}.qml"
            self.assertTrue(path.exists(), page_name)
            lines = path.read_text(encoding="utf-8").splitlines()
            start = next(index for index, line in enumerate(lines) if line.startswith("PageBase {"))
            depth = 0
            direct = []
            for line_number in range(start, len(lines)):
                line = lines[line_number]
                stripped = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', "", line).split("//", 1)[0]
                if line_number > start and depth == 1:
                    match = re.match(r"^\s{4}([A-Za-z_][A-Za-z0-9_]*)(?:\s*\{|\.)", line)
                    if match and not line.lstrip().startswith("Component."):
                        direct.append((match.group(1), line_number + 1))
                depth += stripped.count("{") - stripped.count("}")
            self.assertEqual(depth, 0, page_name)
            self.assertEqual([name for name, _ in direct if name in invalid], [], (page_name, direct))
            visual = [name for name, _ in direct if name not in invalid and name != "Component"]
            self.assertEqual(len(visual), 1, (page_name, direct))


if __name__ == "__main__":
    unittest.main()
