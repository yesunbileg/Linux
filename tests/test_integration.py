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
        self.assertEqual(registry.count("category:"), 10)
        self.assertIn('label: "Input"', registry)
        self.assertIn('label: "Maintenance"', registry)
        self.assertIn('label: "Syncthing"', registry)
        self.assertIn('label: "Backup & Recovery"', registry)
        self.assertNotIn("sudo", registry.lower())
        self.assertNotIn("sudo", (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8").lower())
        tools = (ROOT / "qml/yesko/pages/ToolsPage.qml").read_text(encoding="utf-8")
        self.assertNotIn("Other checklist", tools)
        self.assertNotIn('label: "Syncthing"', tools)
        syncthing = (ROOT / "qml/yesko/pages/SyncthingPage.qml").read_text(encoding="utf-8")
        self.assertIn('runAction("tools", "syncthing"', syncthing)
        output = (ROOT / "qml/yesko/components/OutputCard.qml").read_text(encoding="utf-8")
        self.assertIn("Show technical details", output)
        backend = (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        self.assertIn("operationModule", backend)
        self.assertIn("operationStartedAt", backend)
        self.assertIn('Quickshell.env("HOME") + "/.local/bin/yesko-control"', backend)
        self.assertNotIn('/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/bin/yesko-control', backend)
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

    def test_release_runtime_dependencies_are_present_and_stock_splitbutton_is_used(self) -> None:
        registry = (ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        media = (ROOT / "qml/yesko/pages/MediaPage.qml").read_text(encoding="utf-8")
        for name in ("SettingsStack.qml", "InputPage.qml", "HotkeyDetailPage.qml", "BackupPage.qml"):
            self.assertTrue((ROOT / "qml/yesko/components" / name).exists() or (ROOT / "qml/yesko/pages" / name).exists(), name)
        self.assertNotIn("menuCloseOnItemSelected", media)
        stock = Path("/mnt/work/ARCHIVE/system/custom-layer/20260801-155711/files/home/home/.config/quickshell/caelestia/components/controls/SplitButton.qml")
        if stock.exists():
            self.assertNotIn("menuCloseOnItemSelected", stock.read_text(encoding="utf-8"))
        manifest = (ROOT / "manifest.json").read_text(encoding="utf-8")
        update = (ROOT / "src/yesko_control/update.py").read_text(encoding="utf-8")
        self.assertIn('"manifest.json"', manifest)
        self.assertIn("if not expanded.is_absolute()", update)

    def test_request_and_rollback_lifecycles_have_single_cleanup_contract(self) -> None:
        backend = (ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        close_dialog = (ROOT / "qml/yesko/components/CloseTaskDialog.qml").read_text(encoding="utf-8")
        self.assertIn("terminalResult", backend)
        self.assertIn("requestId = expectedRequestId", backend)
        self.assertIn('runUpdateOperation("rollback"', backend)
        rollback_function = backend[backend.index("function runUpdateOperation"):backend.index("function cancelTask")]
        self.assertIn('begin("update", "Update · " + operation, "updates", false, operation === "rollback")', rollback_function)
        self.assertIn("operationCritical", backend)
        self.assertIn("if (!operationCritical)", backend)
        self.assertIn("pendingFlow", close_dialog)
        self.assertIn("stopAndClose", close_dialog)
        center = (ROOT / "qml/yesko/ControlCenter.qml").read_text(encoding="utf-8")
        self.assertIn("root.backend.authVisible || root.backend.confirmationVisible", center)

        update = (ROOT / "src/yesko_control/update.py").read_text(encoding="utf-8")
        self.assertIn("safety snapshot restored", update)
        self.assertIn("restored_and_verified", update)

    def test_cached_pages_and_subpages_refresh_and_reset(self) -> None:
        pages = (ROOT / "qml/yesko/Pages.qml").read_text(encoding="utf-8")
        stack = (ROOT / "qml/yesko/components/SettingsStack.qml").read_text(encoding="utf-8")
        self.assertIn("pageActivated", pages)
        self.assertIn("pageDeactivated", pages)
        self.assertIn("while (root.nState.subPageIdxStack.length > 0)", pages)
        self.assertIn("resetToRoot", stack)
        self.assertIn("reducedMotion", stack)
        for page in ("InputPage.qml", "MediaPage.qml", "DownloadsPage.qml", "BackupPage.qml"):
            self.assertIn("function pageActivated", (ROOT / "qml/yesko/pages" / page).read_text(encoding="utf-8"))

    def test_controls_are_confirmed_accessible_and_serialized(self) -> None:
        toggle = (ROOT / "qml/yesko/components/StableToggleRow.qml").read_text(encoding="utf-8")
        sensitivity = (ROOT / "qml/yesko/components/SensitivityDock.qml").read_text(encoding="utf-8")
        center = (ROOT / "qml/yesko/ControlCenter.qml").read_text(encoding="utf-8")
        self.assertIn("Accessible.role", toggle)
        self.assertIn("Keys.onSpacePressed", toggle)
        self.assertNotIn("root.checked =", toggle)
        self.assertIn("pendingPointer", sensitivity)
        self.assertIn("dispatchNext", sensitivity)
        self.assertNotIn("TapHandler", sensitivity)
        self.assertIn('Accessible.name: "Add hotkey"', center)
        self.assertIn("Keys.onReturnPressed", center)

    def test_hotkey_save_validation_and_draft_preservation(self) -> None:
        page = (ROOT / "qml/yesko/pages/HotkeyDetailPage.qml").read_text(encoding="utf-8")
        self.assertIn("F(?:[1-9]|1[0-2])", page)
        self.assertIn("reserved for clipboard history", page)
        self.assertIn("savePending", page)
        self.assertIn("root.nState.closeSubPage()", page)
        self.assertIn("result.ok === true", page)
        self.assertIn("is_valid_hotkey_key", (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8"))

    def test_backup_payload_and_view_are_bounded_and_virtualized(self) -> None:
        core = (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8")
        page = (ROOT / "qml/yesko/pages/BackupPage.qml").read_text(encoding="utf-8")
        self.assertIn("snapshot_limit = 100", core)
        self.assertIn('"snapshot_truncated"', core)
        self.assertIn("ListView", page)
        self.assertIn("reuseItems: true", page)
        self.assertNotIn("Repeater", page)

    def test_pagebase_root_children_follow_single_visual_host_contract(self) -> None:
        registry = (ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        page_names = re.findall(r"^        Component\s*\{\s*([A-Za-z0-9_]+)\s*\{", registry, re.M)
        self.assertEqual(len(page_names), 10)
        invalid = {"Timer", "Connections", "FolderDialog", "Component", "QtObject", "Instantiator",
                   "ListModel", "Action", "Shortcut", "Process", "FileDialog"}
        for page_name in page_names:
            # SettingsStack is the visual host for the cached InputPage and its
            # HotkeyDetailPage subpage; it is intentionally not a page file.
            path = ROOT / "qml/yesko/pages" / ("InputPage.qml" if page_name == "SettingsStack" else f"{page_name}.qml")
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
