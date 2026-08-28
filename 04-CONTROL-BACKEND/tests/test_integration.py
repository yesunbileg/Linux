from __future__ import annotations

import json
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
        qmllint = shutil.which("qmllint")
        overlay_root = HOME / ".config" / "quickshell" / "caelestia"
        if qmllint is None:
            self.skipTest("qmllint is not installed in this test environment")
        if not overlay_root.is_dir():
            self.skipTest("Caelestia is not installed in this test environment")
        files = [str(path) for path in sorted((GUI_ROOT / "qml" / "yesko").rglob("*.qml"))]
        result = subprocess.run([qmllint, "-v", "-I", str(overlay_root), *files],
                                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
        self.assertEqual(result.returncode, 0, result.stdout)

    def test_user_navigation_and_safety_contract(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageRegistry.qml").read_text(encoding="utf-8")
        self.assertEqual(registry.count("category:"), 8)
        self.assertNotIn('label: "Home"', registry)
        self.assertIn('label: "Media"', registry)
        self.assertIn('label: "Input"', registry)
        self.assertIn('label: "Macros", icon: "automation", description: "Record and play action sequences", category: "input"', registry)
        self.assertNotIn('label: "Maintenance"', registry)
        self.assertNotIn('label: "Utilities"', registry)
        self.assertIn('label: "Syncthing", icon: "sync", description: "Local file synchronization", category: "syncthing"', registry)
        self.assertIn('label: "DNS Protection"', registry)
        self.assertIn('label: "Syncthing"', registry.split("readonly property list<var> commands", 1)[0])
        self.assertNotIn('label: "Other"', registry.split("readonly property list<var> commands", 1)[0])
        self.assertIn('label: "Others", icon: "apps", description: "Additional YCC feature sources", category: "others"', registry)
        self.assertIn('label: "Commits"', registry)
        self.assertNotIn('label: "Hotkeys"', registry.split("readonly property list<var> commands", 1)[0])
        page_definitions = registry.split("readonly property list<var> commands", 1)[0]
        components = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        self.assertNotIn("ScreenToTextPage", components)
        self.assertIn("OthersPage", components)
        others = (GUI_ROOT / "qml/yesko/pages/OthersPage.qml").read_text(encoding="utf-8")
        self.assertIn('title: "Calculator"', others)
        self.assertIn('folder: "15-CALCULATOR"', others)
        self.assertIn("Keyboard Calculator key opens the native Standard Calculator", others)
        self.assertIn("dedicated keyboard Calculator key", others)
        self.assertIn('title: "Screen to Text"', others)
        self.assertIn('folder: "03-SCREEN-TO-TEXT"', others)
        self.assertIn("OCR capture remains available from Input and the dedicated keyboard shortcut", others)
        self.assertNotIn("StateLayer", others)
        self.assertIn('text: "Features"', others)
        self.assertIn('text: "Hotkeys"', others)
        self.assertIn("HotkeysSection", others)
        self.assertIn("FeatureInfoCard", others)
        self.assertIn("other-features.json", others)
        tracked = subprocess.run(["git", "-C", str(ROOT), "ls-files"], text=True,
                                 stdout=subprocess.PIPE, check=True).stdout.splitlines()
        self.assertIn("data/other-features.json", tracked)
        self.assertIn("data/other-features.backup.json", tracked)
        self.assertIn("TextButton", others)
        self.assertNotIn("runAction", others)
        self.assertIn('screen_to_text_languages', (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8"))
        self.assertIn('function indexFor(id: string)', registry)
        self.assertIn('pageId: "repository"', registry)
        self.assertNotIn('page: 7', registry)
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["commands"]["screen_to_text"], "../03-SCREEN-TO-TEXT/bin/screen-to-text")
        self.assertEqual(manifest["commands"]["macro_recorder"], "../16-MACRO-RECORDER/bin/yesko-macro")
        self.assertNotIn("sudo", registry.lower())
        self.assertNotIn("sudo", (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8").lower())
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/ToolsPage.qml").exists())
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/UpdatesPage.qml").exists())
        syncthing = (GUI_ROOT / "qml/yesko/pages/SyncthingPage.qml").read_text(encoding="utf-8")
        self.assertIn('runAction("tools", "syncthing"', syncthing)
        self.assertIn("toolState.syncthing === true", syncthing)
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
        self.assertNotIn('/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/02-GUI-DESIGN/bin/yesko-control', backend)
        sensitivity = (GUI_ROOT / "qml/yesko/components/SensitivityDock.qml").read_text(encoding="utf-8")
        self.assertFalse((GUI_ROOT / "qml/yesko/components/PointerCurve.qml").exists())
        self.assertFalse((GUI_ROOT / "qml/yesko/components/ScrollCurve.qml").exists())
        self.assertIn("pointer_set", sensitivity)
        self.assertIn("scroll_set", sensitivity)
        self.assertIn('scroll_factor: "0.30"', (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8"))

    def test_project_structure_has_no_runtime_or_machine_specific_source_leaks(self) -> None:
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertTrue(all(not value.startswith("/mnt/work/") for value in manifest["commands"].values()))
        self.assertEqual(manifest["integration"]["auth_broker"], "~/.local/libexec/yesko-control/auth-broker")
        self.assertEqual(manifest["integration"]["project_link"], "~/YESKO-CONTROL-CENTER")
        self.assertTrue((ROOT / "src/native/yesko-auth-broker.c").is_file())
        self.assertFalse((ROOT / "runtime").exists())
        self.assertFalse((ROOT / "libexec/yesko-auth-broker.c").exists())
        self.assertTrue((ROOT / "docs/architecture.md").is_file())
        tracked = subprocess.run(["git", "-C", str(ROOT), "ls-files"], text=True,
                                 stdout=subprocess.PIPE, check=True).stdout.splitlines()
        self.assertFalse(any("__pycache__" in path or path.endswith((".pyc", ".pyo")) for path in tracked))
        self.assertIn("data/hotkey-notes.json", tracked)
        launcher = (ROOT / "bin/yesko-control").read_text(encoding="utf-8")
        self.assertIn('sys.pycache_prefix = str(CACHE_HOME / "yesko-control" / "python")', launcher)
        self.assertFalse(any("/mnt/work/" in path.read_text(encoding="utf-8")
                             for path in (GUI_ROOT / "qml/yesko").rglob("*.qml")))

    def test_media_page_uses_stock_compact_multi_select_flow(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        media = (GUI_ROOT / "qml/yesko/pages/MediaPage.qml").read_text(encoding="utf-8")
        backend = (GUI_ROOT / "qml/yesko/Backend.qml").read_text(encoding="utf-8")
        self.assertIn("Component { MediaPage {} }", registry)
        self.assertIn('placeholderText: "Paste a YouTube URL"', media)
        self.assertIn("SplitButton", media)
        self.assertIn('fallbackText: "Video"', media)
        self.assertIn('fallbackText: "Audio"', media)
        self.assertIn('text: "Options"', media)
        self.assertIn("readonly property list<MenuItem> optionItems", media)
        self.assertIn("id: optionsMenu", media)
        self.assertIn("property bool showSwitch: true", media)
        self.assertNotIn("root.videoFormatsEnabled ? Colours.palette.m3primary", media)
        self.assertNotIn("root.audioFormatsEnabled ? Colours.palette.m3primary", media)
        self.assertIn("attachSideY: Menu.Bottom", media)
        self.assertNotIn("id: advancedPanel", media)
        self.assertNotIn("menuCloseOnItemSelected", media)
        self.assertIn("extras_by_mode", media)
        self.assertIn('text: "Up to 1080p + Best Audio"', media)
        self.assertIn('modes: "video-1080"', media)
        self.assertIn("function downloadUpTo1080", media)
        self.assertIn('text: "Original Opus · Best Audio"', media)
        self.assertIn('modes: "audio-opus"', media)
        self.assertIn("function downloadOriginalOpus", media)
        self.assertIn('text: "Lyrics"', media)
        self.assertIn("operationProgressReliable", backend)
        self.assertIn("downloadProbeData", backend)
        self.assertIn("yesko-downloads.json", backend)
        self.assertIn("atomicWrites: true", backend)
        self.assertIn("persistDownloadPreferences", backend)
        self.assertIn('root.locationSaved ? "Saved" : "Save location"', media)

    def test_lyrics_are_owned_by_yesko_media_and_stock_widget_is_restored(self) -> None:
        media = (GUI_ROOT / "qml/yesko/pages/MediaPage.qml").read_text(encoding="utf-8")
        section = (GUI_ROOT / "qml/yesko/components/LyricsSection.qml").read_text(encoding="utf-8")
        menu = (GUI_ROOT / "qml/yesko/components/LyricsLibraryMenu.qml").read_text(encoding="utf-8")
        panel = (GUI_ROOT / "qml/yesko/components/FloatingLyricsPanel.qml").read_text(encoding="utf-8")
        host = (GUI_ROOT / "qml/yesko/components/LyricsOverlayHost.qml").read_text(encoding="utf-8")
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        self.assertIn("LyricsSection", media)
        self.assertIn("LyricsLibraryMenu", section)
        self.assertIn("backend: root.backend", section)
        for action in ("importFile", "pasteLyrics", "youtubeCaptions", "saveCurrent", "openLibrary"):
            self.assertIn(action, menu)
        self.assertNotIn("/mnt/work/", menu)
        self.assertFalse((GUI_ROOT / "qml/yesko/components/LocalLyrics.qml").exists())
        self.assertIn("beginDashboardDrag", section)
        for behavior in ("beginWindowDrag", "beginResize", "endResize"):
            self.assertIn(behavior, panel)
        self.assertIn("FloatingLyricsPanel", host)
        self.assertIn("FloatingLyricsDragProxy", host)
        self.assertEqual(manifest["state"]["floating_lyrics"], "~/.local/state/quickshell/caelestia/yesko-floating-lyrics.json")
        stock_root = Path("/etc/xdg/quickshell/caelestia")
        local_root = Path.home() / ".config/quickshell/caelestia"
        for relative in (
            "modules/dashboard/Media.qml",
            "modules/dashboard/media/LyricsAndSelector.qml",
            "modules/dashboard/media/LyricList.qml",
            "modules/drawers/Interactions.qml",
            "modules/drawers/Panels.qml",
            "modules/drawers/Regions.qml",
        ):
            if (stock_root / relative).exists() and (local_root / relative).exists():
                self.assertEqual((stock_root / relative).read_text(encoding="utf-8"),
                                 (local_root / relative).read_text(encoding="utf-8"), relative)
        for relative in (
            "services/FloatingLyrics.qml",
            "services/LocalLyrics.qml",
            "modules/dashboard/FloatingLyricsPanel.qml",
            "modules/dashboard/FloatingLyricsDragProxy.qml",
            "modules/dashboard/media/LyricsLibraryMenu.qml",
        ):
            self.assertFalse((local_root / relative).exists(), relative)
    def test_release_runtime_dependencies_are_present_and_stock_splitbutton_is_used(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        media = (GUI_ROOT / "qml/yesko/pages/MediaPage.qml").read_text(encoding="utf-8")
        for name in ("SettingsStack.qml", "InputPage.qml", "HotkeyDetailPage.qml", "RepositoryPage.qml", "PowerPage.qml", "DnsPage.qml"):
            self.assertTrue((GUI_ROOT / "qml/yesko/components" / name).exists() or (GUI_ROOT / "qml/yesko/pages" / name).exists(), name)
        self.assertNotIn("menuCloseOnItemSelected", media)
        stock = Path("/etc/xdg/quickshell/caelestia/components/controls/SplitButton.qml")
        if stock.exists():
            self.assertNotIn("menuCloseOnItemSelected", stock.read_text(encoding="utf-8"))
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
        for page in ("InputPage.qml", "MediaPage.qml", "RepositoryPage.qml"):
            self.assertIn("function pageActivated", (GUI_ROOT / "qml/yesko/pages" / page).read_text(encoding="utf-8"))

        for legacy_page in ("HealthPage.qml", "OtherPage.qml", "DownloadsPage.qml"):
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
        self.assertIn('runAction("tools", "screen_to_text", {})', input_page)
        self.assertNotIn('text: "Action macros"', input_page)
        self.assertNotIn('moduleData("macros")', input_page)
        components = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        self.assertIn("MacroPage", components)
        self.assertIn("MacroDetailPage", components)
        macro_root = (GUI_ROOT / "qml/yesko/pages/MacroPage.qml").read_text(encoding="utf-8")
        self.assertIn('title: "Macros"', macro_root)
        self.assertIn('text: "Action macros"', macro_root)
        self.assertIn("sampled mouse/touchpad cursor paths", macro_root)
        self.assertIn("Scroll is ignored", macro_root)
        self.assertIn("openSubPage(1)", macro_root)
        self.assertIn('moduleData("macros")', macro_root)
        macro_page = (GUI_ROOT / "qml/yesko/pages/MacroDetailPage.qml").read_text(encoding="utf-8")
        self.assertIn('runTask("macros", "record"', macro_page)
        self.assertIn("Alt+F9 starts and saves recording", macro_page)
        self.assertIn('runAction("macros", "play"', macro_page)
        self.assertIn('"macros", "delete"', macro_page)
        self.assertFalse((GUI_ROOT / "qml/yesko/pages/ScreenToTextPage.qml").exists())

    def test_hotkey_save_validation_and_draft_preservation(self) -> None:
        page = (GUI_ROOT / "qml/yesko/pages/HotkeyDetailPage.qml").read_text(encoding="utf-8")
        self.assertIn("F(?:[1-9]|1[0-2])", page)
        self.assertIn("Alt+1…4 are clipboard history", page)
        self.assertIn("savePending", page)
        self.assertIn("root.nState.closeSubPage()", page)
        self.assertIn("result.ok === true", page)
        self.assertIn("TextArea", page)
        self.assertIn("dirty", page)
        self.assertIn("Keys.onEscapePressed", page)
        self.assertNotIn('text: "Text hotkeys"', page)
        self.assertIn("is_valid_hotkey_key", (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8"))

    def test_hotkey_notes_use_durable_atomic_storage(self) -> None:
        page = (GUI_ROOT / "qml/yesko/pages/HotkeysSection.qml").read_text(encoding="utf-8")
        self.assertIn('import Quickshell.Io', page)
        self.assertIn('YESKO_PROJECT_ROOT', page)
        self.assertIn('root.projectRoot + "/data/hotkey-notes.json"', page)
        self.assertIn('Quickshell.env("HOME") + "/YESKO-CONTROL-CENTER/04-CONTROL-BACKEND"', page)
        self.assertTrue((ROOT / "data" / "README.md").exists())
        self.assertIn('atomicWrites: true', page)
        self.assertIn('blockWrites: true', page)
        self.assertIn('onLoaded: root.loadNotes(text())', page)
        self.assertIn('onLoadFailed:', page)
        self.assertIn('legacyPreferences.notesJson', page)
        self.assertIn('onSaveFailed:', page)

    def test_rebuilt_ui_hierarchy_feedback_and_collection_states(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        module = (GUI_ROOT / "qml/yesko/pages/ModulePage.qml").read_text(encoding="utf-8")
        repository = (GUI_ROOT / "qml/yesko/pages/RepositoryPage.qml").read_text(encoding="utf-8")
        collection = (GUI_ROOT / "qml/yesko/components/CollectionStateContainer.qml").read_text(encoding="utf-8")
        auth = (GUI_ROOT / "qml/yesko/components/AuthDialog.qml").read_text(encoding="utf-8")
        close = (GUI_ROOT / "qml/yesko/components/CloseTaskDialog.qml").read_text(encoding="utf-8")
        output = (GUI_ROOT / "qml/yesko/components/OutputCard.qml").read_text(encoding="utf-8")

        self.assertFalse((GUI_ROOT / "qml/yesko/pages/OverviewPage.qml").exists())
        self.assertNotIn("OverviewPage", registry)
        self.assertIn("PowerPage", registry)
        self.assertIn("DnsPage", registry)
        self.assertIn("RepositoryPage", registry)
        self.assertNotIn("ModulePage {", registry)
        self.assertIn("StyledRadioButton", module)
        self.assertIn('text: "Managed DNS"', module)
        self.assertIn("Technical details", module)
        for state in ("Loading", "Empty", "Error", "Unavailable", "Ready"):
            self.assertIn(state, collection)
        self.assertIn('text: "Push to GitHub"', repository)
        self.assertIn('placeholderText: "Change note"', repository)
        self.assertIn('text: root.changes.length ? "Add a note, then upload your changes."', repository)
        self.assertIn('text: "Commit history"', repository)
        self.assertIn('text: "Authorize"', auth)
        self.assertIn('"Cancel request and close"', close)
        self.assertIn('"Run in background"', close)
        self.assertNotIn('"Done ✓"', output)
        self.assertNotIn('"Action failed"', output)

    def test_backup_payload_and_view_are_bounded_and_virtualized(self) -> None:
        core = (ROOT / "src/yesko_control/core.py").read_text(encoding="utf-8")
        repository_source = (ROOT / "src/yesko_control/repository.py").read_text(encoding="utf-8")
        page = (GUI_ROOT / "qml/yesko/pages/RepositoryPage.qml").read_text(encoding="utf-8")
        self.assertIn("snapshot_limit = 100", core)
        self.assertIn('"snapshot_truncated"', core)
        self.assertIn('"module": "repository"', repository_source)
        self.assertIn("ListView", page)
        self.assertIn("reuseItems: true", page)
        self.assertNotIn("Repeater", page)

    def test_pagebase_root_children_follow_single_visual_host_contract(self) -> None:
        registry = (GUI_ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        page_names = re.findall(r"^        Component\s*\{\s*([A-Za-z0-9_]+)\s*\{", registry, re.M)
        self.assertEqual(len(page_names), 8)
        invalid = {"Timer", "Connections", "FolderDialog", "QtObject", "Instantiator",
                   "ListModel", "Action", "Shortcut", "Process", "FileDialog"}
        for page_name in [*page_names, "MacroPage"]:
            # SettingsStack is the visual host for cached root/detail pages and
            # is intentionally not itself a page file. MacroPage is checked
            # explicitly because the registry regex sees both stacks by their
            # shared wrapper type.
            wrapper_targets = {"SettingsStack": "InputPage", "PowerPage": "ModulePage", "DnsPage": "ModulePage"}
            path = GUI_ROOT / "qml/yesko/pages" / f"{wrapper_targets.get(page_name, page_name)}.qml"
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
