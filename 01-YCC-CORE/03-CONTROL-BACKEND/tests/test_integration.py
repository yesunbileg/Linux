from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
GUI_ROOT = ROOT.parent / "02-GUI-DESIGN"
HOME = Path.home()


class IntegrationTests(unittest.TestCase):
    def test_installed_overlay_matches_project_source(self) -> None:
        if os.environ.get("YESKO_VALIDATE_INSTALLED_OVERLAY") != "1":
            self.skipTest("Set YESKO_VALIDATE_INSTALLED_OVERLAY=1 after an intentional live reapply")
        source = GUI_ROOT / "qml" / "yesko"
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
        factory = (GUI_ROOT / "qml" / "yesko" / "WindowFactory.qml").read_text(encoding="utf-8")
        backend = (GUI_ROOT / "qml" / "yesko" / "Backend.qml").read_text(encoding="utf-8")
        self.assertIn("property var activeWindow: null", factory)
        self.assertIn("if (activeWindow)", factory)
        self.assertIn("Component.onDestruction", backend)
        self.assertNotIn("repeat: true", backend)
        self.assertNotIn("running: true", backend)

    def test_password_ui_is_masked_cleared_and_not_argv_or_environment(self) -> None:
        dialog = (GUI_ROOT / "qml" / "yesko" / "components" / "AuthDialog.qml").read_text(encoding="utf-8")
        backend = (GUI_ROOT / "qml" / "yesko" / "Backend.qml").read_text(encoding="utf-8")
        self.assertIn("TextInput.Password", dialog)
        self.assertIn('password.text = ""', dialog)
        self.assertIn('taskProc.write(password + "\\n")', backend)
        self.assertIn('authProc.write(password + "\\n")', backend)
        self.assertNotIn("clipboard", dialog.lower() + backend.lower())
        self.assertNotIn("environment:", backend)

    def test_qml_lints(self) -> None:
        qt6 = Path("/usr/lib/qt6/bin/qmllint")
        if not qt6.is_file():
            self.skipTest("Qt 6 qmllint is not installed")
        # An invalid control proves this invokes the parser, not --version.
        with __import__('tempfile').TemporaryDirectory() as raw:
            invalid = Path(raw) / "Invalid.qml"
            invalid.write_text("import QtQuick\nItem { invalid syntax ", encoding="utf-8")
            rejected = subprocess.run([str(qt6), str(invalid)], capture_output=True, text=True)
            self.assertNotEqual(rejected.returncode, 0)
        files = sorted((GUI_ROOT / "qml/yesko").rglob("*.qml"))
        result = subprocess.run([str(qt6), "-I", str(HOME / ".config/quickshell/caelestia"), *map(str, files)],
                                text=True, capture_output=True, timeout=45)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        # qs.* tooling import warnings are not a semantic/runtime approval.


    def test_phone_page_opens_the_custom_settings_directly(self) -> None:
        page = (GUI_ROOT / "qml/yesko/pages/PhonePage.qml").read_text(encoding="utf-8")
        self.assertNotRegex(page, r"Phone [1-6]|phone[1-6]|openPhone\(")
        for action in ("discover", "run", "setup-wifi"):
            self.assertIn(f'runAction("phone", "{action}"', page)
        self.assertIn('runActionWithInput("phone", "pair"', page)
        self.assertIn("TextInput.Password", page)
        self.assertIn("saved_wifi", page)

    def test_phone_page_connects_directly_from_saved_device_rows(self) -> None:
        page = (GUI_ROOT / "qml/yesko/pages/PhonePage.qml").read_text(encoding="utf-8")
        self.assertIn('text: "Saved devices"', page)
        self.assertIn("model: root.savedDevices", page)
        self.assertIn("saved_devices", page)
        self.assertIn("root.connectSaved(savedRow.modelData.endpoint)", page)
        self.assertIn('submitPhone("Wi-Fi", "", address, true)', page)
        self.assertIn("values.identity = saved.identity", page)
        self.assertIn('device.connection === "Wi-Fi" && device.serial === address', page)

    def test_user_navigation_and_safety_contract(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageRegistry.qml").read_text(encoding="utf-8")
        self.assertEqual(registry.count("category:"), 7)
        self.assertNotIn('label: "Home"', registry)
        self.assertNotIn('label: "Media"', registry)
        self.assertIn('label: "Input"', registry)
        self.assertIn('description: "Run saved combos"', registry)
        self.assertIn('label: "Phone", icon: "smartphone", description: "USB and Wi-Fi phone control", category: "tools"', registry)
        self.assertIn('label: "Browser Scripts", icon: "web", description: "Editable userscript reference cards", category: "tools"', registry)
        self.assertNotIn('label: "Maintenance"', registry)
        self.assertNotIn('label: "Utilities"', registry)
        self.assertNotIn('label: "Power"', registry)
        self.assertNotIn('label: "DNS Protection"', registry)
        self.assertNotIn('label: "Syncthing"', registry.split("readonly property list<var> commands", 1)[0])
        self.assertNotIn('label: "Other"', registry.split("readonly property list<var> commands", 1)[0])
        self.assertIn('label: "Others", icon: "apps", description: "Additional YCC feature sources", category: "others"', registry)
        self.assertNotIn('label: "Commits"', registry)
        self.assertNotIn('label: "Hotkeys"', registry.split("readonly property list<var> commands", 1)[0])
        page_definitions = registry.split("readonly property list<var> commands", 1)[0]
        components = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        self.assertNotIn("ScreenToTextPage", components)
        self.assertIn("OthersPage", components)
        self.assertIn("OtherFeatureDetailPage", components)
        self.assertIn("BrowserScriptsPage", components)
        self.assertIn("PhonePage", components)
        self.assertIn("BrowserScriptDetailPage", components)
        self.assertNotIn('featureKey: "browser-scripts"', components)
        others = (GUI_ROOT / "qml/yesko/pages/OthersPage.qml").read_text(encoding="utf-8")
        catalog = (GUI_ROOT / "qml/yesko/pages/OtherFeatureCatalog.qml").read_text(encoding="utf-8")
        detail = (GUI_ROOT / "qml/yesko/pages/OtherFeatureDetailPage.qml").read_text(encoding="utf-8")
        self.assertIn('title: "Calculator"', catalog)
        self.assertIn('folder: "08-CALCULATOR"', catalog)
        self.assertIn("Super+Calculator opens the native Standard Calculator", catalog)
        self.assertIn("dedicated keyboard Calculator key", catalog)
        self.assertIn('title: "Screen to Text"', catalog)
        self.assertIn('folder: "02-SCREEN-TO-TEXT"', catalog)
        self.assertIn("OCR capture remains available from Input and the dedicated keyboard shortcut", catalog)
        self.assertIn('title: "Power"', catalog)
        self.assertIn('title: "NextDNS"', catalog)
        self.assertIn('title: "Syncthing"', catalog)
        self.assertIn('title: "Thunar"', catalog)
        self.assertIn('title: "Y Editor"', catalog)
        self.assertIn('folder: "14-Y-EDITOR"', catalog)
        self.assertIn('featureKey: "y-editor"', components)
        self.assertIn('runAction("tools", "y_editor_set"', detail)
        self.assertIn('featureKey: "thunar"', components)
        self.assertIn('folder: "06-BATTERY-CONTROL"', catalog)
        self.assertIn('folder: "01-YCC-CORE/03-CONTROL-BACKEND"', catalog)
        self.assertNotIn('key: "browser-scripts"', catalog)
        self.assertNotIn("StateLayer", others)
        self.assertIn('text: "Features"', others)
        self.assertIn('text: "Hotkeys"', others)
        self.assertIn("HotkeysSection", others)
        self.assertIn("NavRow", others)
        self.assertIn("root.nState.openSubPage(index + 1)", others)
        self.assertIn("OtherFeatureCatalog", others)
        self.assertIn("other-features.json", catalog + detail)
        self.assertIn("Changes save automatically", detail)
        self.assertIn("onTextEdited", detail)
        self.assertNotIn('text: "Save changes"', detail)
        self.assertIn('text: "Discard draft and reload"', detail)
        self.assertIn('text: "Safe 80%"', detail)
        self.assertIn('text: "Full 100%"', detail)
        self.assertIn('text: "Auto 100 → 80"', detail)
        self.assertIn('text: "NextDNS"', detail)
        self.assertIn('runAction("tools", "syncthing"', detail)
        self.assertIn('requestConfirmation("battery", mode', detail)
        self.assertIn('requestConfirmation(', detail)
        for name in ("other-features.json", "other-features.backup.json"):
            path = ROOT / "data" / name
            self.assertTrue(path.is_file(), path)
            ignored = subprocess.run(
                ["git", "-C", str(ROOT.parent.parent), "check-ignore", "-q", str(path)],
                check=False,
            )
            self.assertNotEqual(ignored.returncode, 0, f"tracked data must not be ignored: {path}")
        self.assertIn("TextButton", others)
        self.assertNotIn("runAction", others)
        self.assertIn('screen_to_text_languages', (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8"))
        self.assertIn('function indexFor(id: string)', registry)
        self.assertNotIn('pageId: "repository"', registry)
        self.assertNotIn('page: 7', registry)
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["commands"]["screen_to_text"], "../../02-SCREEN-TO-TEXT/bin/screen-to-text")
        self.assertEqual(manifest["commands"]["four_finger_tap"], "../../04-TOUCHPAD-GESTURES/bin/four-finger-tap-control")
        self.assertEqual(manifest["commands"]["macro_recorder"], "../../09-MACRO-RECORDER/bin/yesko-macro")
        self.assertEqual(manifest["commands"]["phone_control"], "../../13-TERMINA-HOTKEYS/bin/phone-control")
        self.assertEqual(manifest["commands"]["y_editor_control"], "../../14-Y-EDITOR/bin/y-editor-control")
        self.assertNotIn("wallpaper", manifest["commands"])
        self.assertNotIn("sudo", registry.lower())
        self.assertNotIn("sudo", (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8").lower())
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/ToolsPage.qml").exists())
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/UpdatesPage.qml").exists())
        for removed in ("PowerPage.qml", "DnsPage.qml", "SyncthingPage.qml", "ModulePage.qml"):
            self.assertFalse((GUI_ROOT / "qml/yesko/pages" / removed).exists(), removed)
        nav = (GUI_ROOT / "qml/yesko/NavPane.qml").read_text(encoding="utf-8")
        self.assertIn("Search pages and actions", nav)
        self.assertIn("No pages or actions found", nav)
        self.assertIn("Keys.onEscapePressed", nav)
        self.assertIn("Keys.onUpPressed", nav)
        output = (GUI_ROOT / "qml/yesko/components/OutputCard.qml").read_text(encoding="utf-8")
        self.assertIn("Show technical details", output)
        backend = (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        self.assertIn("operationModule", backend)
        self.assertIn("operationStartedAt", backend)
        self.assertIn('Quickshell.env("HOME") + "/.local/bin/yesko-control"', backend)
        self.assertNotIn('/mnt/work/PROJECTS/LINUX/YESKO-CONTROL-CENTER/02-GUI-DESIGN/bin/yesko-control', backend)
        for removed_action in (
            "install_timer", "full_timer", "full_timer_cancel",
            "dns_check", "dns_rollback", "dns_fallback_on", "dns_fallback_off",
        ):
            self.assertNotIn(removed_action, backend)
        sensitivity = (GUI_ROOT / "qml/yesko/components/SensitivityDock.qml").read_text(encoding="utf-8")
        self.assertFalse((GUI_ROOT / "qml/yesko/components/PointerCurve.qml").exists())
        self.assertFalse((GUI_ROOT / "qml/yesko/components/ScrollCurve.qml").exists())
        self.assertIn("pointer_set", sensitivity)
        self.assertIn("scroll_set", sensitivity)
        self.assertIn('scroll_factor: "0.30"', (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8"))

    def test_browser_scripts_are_a_standalone_editable_card_page(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        catalog = (GUI_ROOT / "qml/yesko/pages/BrowserScriptCatalog.qml").read_text(encoding="utf-8")
        page = (GUI_ROOT / "qml/yesko/pages/BrowserScriptsPage.qml").read_text(encoding="utf-8")
        detail = (GUI_ROOT / "qml/yesko/pages/BrowserScriptDetailPage.qml").read_text(encoding="utf-8")

        for key in ("subtitle-copy", "yt-dlp-builder", "chatgpt-exporter"):
            self.assertIn(f'scriptKey: "{key}"', registry)
            self.assertIn(f'key: "{key}"', catalog)
        self.assertIn('fileName: "YESKO-Universal-Subtitle-Copy-Ctrl-C.user.js"', catalog)
        self.assertIn('fileName: "YESKO-yt-dlp-Command-Builder-v2.3.0.user.js"', catalog)
        self.assertIn('fileName: "YESKO-ChatGPT-Exporter-v2.35.1.user.js"', catalog)
        self.assertIn('dataPath: projectRoot + "/data/browser-scripts.json"', catalog)
        self.assertIn("ConnectedRect", page)
        self.assertIn("StateLayer", page)
        self.assertIn("Keys.onReturnPressed", page)
        self.assertIn("activeFocusOnTab: true", page)
        self.assertIn("root.nState.openSubPage(index + 1)", page)
        self.assertIn("StyledTextField", detail)
        self.assertIn("TextArea", detail)
        self.assertIn('text: "Save changes"', detail)
        self.assertIn("dirty", detail)
        self.assertIn("Keys.onEscapePressed", detail)
        self.assertIn("atomicWrites: true", page + detail)
        self.assertIn('runAction("metadata", "save"', detail)
        self.assertNotIn("setText(", detail)

        for name in ("browser-scripts.json", "browser-scripts.backup.json"):
            path = ROOT / "data" / name
            payload = json.loads(path.read_text(encoding="utf-8"))
            self.assertEqual(len(payload["scripts"]), 3)
            ignored = subprocess.run(
                ["git", "-C", str(ROOT.parent.parent), "check-ignore", "-q", str(path)],
                check=False,
            )
            self.assertNotEqual(ignored.returncode, 0, f"tracked data must not be ignored: {path}")

    def test_project_structure_has_no_runtime_or_machine_specific_source_leaks(self) -> None:
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertTrue(all(not value.startswith("/mnt/work/") for value in manifest["commands"].values()))
        self.assertEqual(manifest["integration"]["auth_broker"], "~/.local/libexec/yesko-control/auth-broker")
        self.assertEqual(manifest["integration"]["project_link"], "~/YESKO-CONTROL-CENTER")
        self.assertTrue((ROOT / "src/native/yesko-auth-broker.c").is_file())
        self.assertFalse((ROOT / "runtime").exists())
        self.assertFalse((ROOT / "libexec/yesko-auth-broker.c").exists())
        self.assertTrue((ROOT / "docs/architecture.md").is_file())
        tracked = subprocess.run(["git", "-C", str(ROOT.parent.parent), "ls-files"], text=True,
                                 stdout=subprocess.PIPE, check=True).stdout.splitlines()
        self.assertFalse(any("__pycache__" in path or path.endswith((".pyc", ".pyo")) for path in tracked))
        notes = ROOT / "data" / "hotkey-notes.json"
        self.assertTrue(notes.is_file())
        ignored = subprocess.run(
            ["git", "-C", str(ROOT.parent.parent), "check-ignore", "-q", str(notes)],
            check=False,
        )
        self.assertNotEqual(ignored.returncode, 0, "hotkey notes must remain eligible for Git tracking")
        launcher = (ROOT / "bin/yesko-control").read_text(encoding="utf-8")
        self.assertIn('sys.pycache_prefix = str(CACHE_HOME / "yesko-control" / "python")', launcher)
        self.assertFalse(any("/mnt/work/" in path.read_text(encoding="utf-8")
                             for path in (GUI_ROOT / "qml/yesko").rglob("*.qml")))

    def test_release_runtime_dependencies_are_present(self) -> None:
        for name in (
            "SettingsStack.qml", "InputPage.qml", "HotkeyDetailPage.qml",
            "BrowserScriptsPage.qml", "BrowserScriptDetailPage.qml", "OtherFeatureDetailPage.qml",
        ):
            self.assertTrue((GUI_ROOT / "qml/yesko/components" / name).exists() or (GUI_ROOT / "qml/yesko/pages" / name).exists(), name)
        manifest = (ROOT / "manifest.json").read_text(encoding="utf-8")
        update = (ROOT / "src/yesko_control/update.py").read_text(encoding="utf-8")
        self.assertIn('"manifest.json"', manifest)
        self.assertIn("if not expanded.is_absolute()", update)

    def test_request_and_rollback_lifecycles_have_single_cleanup_contract(self) -> None:
        backend = (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        close_dialog = (GUI_ROOT / "qml/yesko/components/CloseTaskDialog.qml").read_text(encoding="utf-8")
        self.assertIn("terminalResult", backend)
        self.assertIn("requestId = expectedRequestId", backend)
        self.assertIn('runUpdateOperation("rollback"', backend)
        rollback_function = backend[backend.index("function runUpdateOperation"):backend.index("function cancelTask")]
        self.assertIn('begin("update", "Update · " + operation, "updates", false, operation === "rollback")', rollback_function)
        self.assertIn("operationCritical", backend)
        self.assertIn("if (!operationCritical)", backend)
        self.assertIn("pendingFlow", close_dialog)
        self.assertIn("stopAndClose", close_dialog)
        center = (GUI_ROOT / "qml/yesko/ControlCenter.qml").read_text(encoding="utf-8")
        self.assertIn("root.backend.authVisible || root.backend.confirmationVisible", center)
        self.assertIn("id: taskDockRect", center)
        task_dock = center[center.index("id: taskDockRect"):center.index("IconButton {")]
        self.assertIn("z: 2", task_dock)
        pages = center[center.index("Pages {"):center.index("SensitivityDock {")]
        self.assertIn("anchors.topMargin: Tokens.padding.extraLarge", pages)
        self.assertNotIn("root.backend.busy", pages)
        self.assertIn('text: "Stop"', center)
        self.assertNotIn("started \" + root.backend.operationStartedAt", center)

        update = (ROOT / "src/yesko_control/update.py").read_text(encoding="utf-8")
        self.assertIn("safety snapshot restored", update)
        self.assertIn("restored_and_verified", update)

    def test_cached_pages_and_subpages_refresh_and_reset(self) -> None:
        pages = (GUI_ROOT / "qml/yesko/Pages.qml").read_text(encoding="utf-8")
        stack = (GUI_ROOT / "qml/yesko/components/SettingsStack.qml").read_text(encoding="utf-8")
        self.assertIn("pageActivated", pages)
        self.assertIn("pageDeactivated", pages)
        self.assertIn("while (root.nState.subPageIdxStack.length > 0)", pages)
        self.assertIn("resetToRoot", stack)
        self.assertIn("reducedMotion", stack)
        self.assertIn("if (root.visible)", stack)
        self.assertIn("if (root.visible && root.depth", stack)
        for page in ("InputPage.qml", "BrowserScriptsPage.qml"):
            self.assertIn("function pageActivated", (GUI_ROOT / "qml/yesko/pages" / page).read_text(encoding="utf-8"))

        for legacy_page in ("HealthPage.qml", "OtherPage.qml", "DownloadsPage.qml", "MediaPage.qml", "RepositoryPage.qml"):
            self.assertFalse((GUI_ROOT / "qml/yesko/pages" / legacy_page).exists(), legacy_page)

    def test_controls_are_confirmed_accessible_and_serialized(self) -> None:
        toggle = (GUI_ROOT / "qml/yesko/components/StableToggleRow.qml").read_text(encoding="utf-8")
        sensitivity = (GUI_ROOT / "qml/yesko/components/SensitivityDock.qml").read_text(encoding="utf-8")
        center = (GUI_ROOT / "qml/yesko/ControlCenter.qml").read_text(encoding="utf-8")
        input_page = (GUI_ROOT / "qml/yesko/pages/InputPage.qml").read_text(encoding="utf-8")
        self.assertIn("Accessible.role", toggle)
        self.assertIn("Keys.onSpacePressed", toggle)
        self.assertNotIn("root.checked =", toggle)
        self.assertIn("pendingPointer", sensitivity)
        self.assertIn("activeKind", sensitivity)
        self.assertIn("interactionOnMove: false", sensitivity)
        self.assertNotIn("enabled: !root.backend.busy", sensitivity)
        self.assertIn("dispatchNext", sensitivity)
        self.assertNotIn("TapHandler", sensitivity)
        self.assertIn('Accessible.name: "Add hotkey"', input_page)
        self.assertIn("Keys.onReturnPressed", input_page)
        self.assertIn("activeFocusOnTab: true", input_page)
        self.assertNotIn("SensitivityDock", input_page)
        self.assertIn("SensitivityDock", center)
        self.assertIn("inputRootPageActive", center)
        self.assertNotIn("focus: true", toggle)
        self.assertIn('label: "Screen to Text"', input_page)
        self.assertIn('label: "Four-finger tap"', input_page)
        self.assertIn('runTask("touchpad", "record_shortcut"', input_page)
        self.assertIn('runAction("tools", "screen_to_text", {})', input_page)
        self.assertNotIn("WindowFactory.hideForTask()", input_page)
        self.assertNotIn("Saved Area OCR", input_page)
        self.assertNotIn("screen_to_text_area", input_page)
        self.assertNotIn("ScreenToTextAreaPage", (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8"))
        self.assertNotIn("screen_to_text_area", (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8"))
        self.assertNotIn('text: "Action macros"', input_page)
        self.assertNotIn('moduleData("macros")', input_page)
        components = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        self.assertIn("MacroPage", components)
        self.assertIn("MacroDetailPage", components)
        macro_root = (GUI_ROOT / "qml/yesko/pages/MacroPage.qml").read_text(encoding="utf-8")
        self.assertIn('title: "Macros"', macro_root)
        self.assertIn('title: "Macros"', macro_root)
        self.assertIn("openSubPage(1)", macro_root)
        self.assertIn('moduleData("macros")', macro_root)
        macro_page = (GUI_ROOT / "qml/yesko/pages/MacroDetailPage.qml").read_text(encoding="utf-8")
        self.assertNotIn('runTask("macros", "record"', macro_page)
        self.assertIn('runAction("macros", "play"', macro_page)
        self.assertNotIn('"macros", "delete"', macro_page)
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/ScreenToTextPage.qml").exists())

    def test_hotkey_save_validation_and_draft_preservation(self) -> None:
        page = (GUI_ROOT / "qml/yesko/pages/HotkeyDetailPage.qml").read_text(encoding="utf-8")
        self.assertIn("[A-Z]", page)
        self.assertIn('["Alt", "Alt+Caps"]', page)
        self.assertNotIn('text: "Alt +"', page)
        self.assertIn("savePending", page)
        self.assertIn("root.nState.closeSubPage()", page)
        self.assertIn("result.ok === true", page)
        self.assertIn('result.action === "snippet_delete"', page)
        self.assertNotIn('root.backend.refreshStatus("hotkeys")', page)
        self.assertIn("TextArea", page)
        self.assertIn("dirty", page)
        self.assertIn("Keys.onEscapePressed", page)
        self.assertNotIn('text: "Text hotkeys"', page)
        self.assertIn("is_valid_hotkey_key", (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8"))

    def test_hotkey_notes_use_durable_atomic_storage(self) -> None:
        page = (GUI_ROOT / "qml/yesko/pages/HotkeysSection.qml").read_text(encoding="utf-8")
        store = (GUI_ROOT / "qml/yesko/pages/OtherHotkeyStore.qml").read_text(encoding="utf-8")
        self.assertIn('import Quickshell.Io', page)
        self.assertIn('YESKO_PROJECT_ROOT', page)
        self.assertIn('OtherHotkeyStore.dataPath', page)
        self.assertIn('dataPath: projectRoot + "/data/hotkey-notes.json"', store)
        self.assertIn('Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/01-YCC-CORE/03-CONTROL-BACKEND"', page)
        self.assertTrue((ROOT / "data" / "README.md").exists())
        self.assertIn('atomicWrites: true', page)
        self.assertIn('blockWrites: true', page)
        self.assertIn('onLoaded: root.loadNotes(text())', page)
        self.assertIn('onLoadFailed:', page)
        self.assertIn('legacyPreferences.notesJson', page)
        self.assertIn('onSaveFailed:', page)

    def test_rebuilt_ui_hierarchy_feedback_and_collection_states(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        detail = (GUI_ROOT / "qml/yesko/pages/OtherFeatureDetailPage.qml").read_text(encoding="utf-8")
        collection = (GUI_ROOT / "qml/yesko/components/CollectionStateContainer.qml").read_text(encoding="utf-8")
        auth = (GUI_ROOT / "qml/yesko/components/AuthDialog.qml").read_text(encoding="utf-8")
        close = (GUI_ROOT / "qml/yesko/components/CloseTaskDialog.qml").read_text(encoding="utf-8")
        output = (GUI_ROOT / "qml/yesko/components/OutputCard.qml").read_text(encoding="utf-8")

        self.assertFalse((GUI_ROOT / "qml/yesko/pages/OverviewPage.qml").exists())
        self.assertNotIn("OverviewPage", registry)
        self.assertNotIn("PowerPage", registry)
        self.assertNotIn("DnsPage", registry)
        self.assertNotIn("SyncthingPage", registry)
        self.assertNotIn("RepositoryPage", registry)
        self.assertNotIn("ModulePage {", registry)
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/ModulePage.qml").exists())
        self.assertIn("StyledRadioButton", detail)
        self.assertIn("StableToggleRow", detail)
        self.assertIn('buttonText: "Open"', detail)
        for state in ("Loading", "Empty", "Error", "Unavailable", "Ready"):
            self.assertIn(state, collection)
        self.assertIn('text: "Authorize"', auth)
        self.assertIn('"Cancel request and close"', close)
        self.assertIn('"Run in background"', close)
        self.assertNotIn('"Done ✓"', output)
        self.assertNotIn('"Action failed"', output)

    def test_normal_update_status_does_not_scan_archive(self) -> None:
        core = (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8")
        start = core.index("def updates_status()")
        end = core.index("\ndef _natural_sort_key(", start)
        status_source = core[start:end]
        self.assertNotIn("YESKO_SNAPSHOT_ROOT", status_source)
        self.assertNotIn('load_manifest()["snapshot"]["root"]', status_source)
        self.assertNotIn(".glob(", status_source)
        self.assertNotIn("_snapshot_status_record", status_source)
        self.assertIn('"archive_access": "explicit_only"', status_source)

    def test_pagebase_root_children_follow_single_visual_host_contract(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        page_names = re.findall(r"^        Component\s*\{\s*([A-Za-z0-9_]+)\s*\{", registry, re.M)
        self.assertEqual(len(page_names), 7)
        invalid = {"Timer", "Connections", "FolderDialog", "QtObject", "Instantiator",
                   "ListModel", "Action", "Shortcut", "Process", "FileDialog"}
        for page_name in (
            "InputPage", "MacroPage", "PhonePage", "BrowserScriptsPage", "BrowserScriptDetailPage",
            "OthersPage", "OtherFeatureDetailPage",
        ):
            path = GUI_ROOT / "qml/yesko/pages" / f"{page_name}.qml"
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
            attached = {"Component", "Keys", "Layout", "Accessible"}
            visual = [name for name, _ in direct if name not in invalid and name not in attached]
            self.assertEqual(len(visual), 1, (page_name, direct))


if __name__ == "__main__":
    unittest.main()
