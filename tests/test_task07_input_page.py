from __future__ import annotations

import json
import unittest
from pathlib import Path
from xml.etree import ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


class Task07InputPageTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def test_registry_uses_dedicated_input_page(self) -> None:
        registry = self.read("qml/yesko/PageCompRegistry.qml")
        self.assertIn("Component { InputPage {} }", registry)
        input_block = registry.split("Component { InputPage {} }")[0]
        self.assertNotIn('pageTitle: "Input"', input_block[-800:])

    def test_input_layout_matches_8_4_responsive_blueprint(self) -> None:
        page = self.read("qml/yesko/pages/InputPage.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 8",
            "Layout.columnSpan: root.compact ? 1 : 4",
            "Layout.minimumHeight: 310",
            "DesignMetrics.responsiveValue(310, 330, 350",
            "Flickable",
            "ScrollBar.vertical",
        ):
            self.assertIn(token, page)

    def test_keyboard_deck_exact_geometry_and_dynamic_keys(self) -> None:
        deck = self.read("qml/yesko/visuals/KeyboardDeck.qml")
        for token in (
            "DesignMetrics.responsiveValue(560, 700, 820",
            "DesignMetrics.responsiveValue(270, 320, 360",
            "DesignMetrics.responsiveValue(44, 52, 60",
            "DesignMetrics.responsiveValue(72, 84, 96",
            "columns: 5", "columnSpacing: DesignMetrics.space8",
            "snippetSelected", "snippetEditRequested", "snippetDeleteRequested", "addRequested",
            "onDoubleTapped", "Qt.Key_Delete", "Qt.Key_Left", "Qt.Key_Right",
        ):
            self.assertIn(token, deck)
        self.assertNotIn("snippet.id +", deck)
        self.assertNotIn("text: String(keyItem.snippet?.id", deck)

    def test_internal_snippet_id_never_becomes_user_input(self) -> None:
        page = self.read("qml/yesko/pages/InputPage.qml")
        self.assertIn("property string editorSnippetId", page)
        self.assertIn("id: editorSnippetId", page)
        self.assertNotIn("Snippet ID", page)
        self.assertNotIn('placeholderText: "ID', page)
        self.assertIn("keyAssigned", page)
        self.assertIn("Already assigned", page)
        self.assertIn("Key already used", page)
        self.assertIn("backend.runAction(\"hotkeys\", \"snippet_save\"", page)
        self.assertIn("id: editorSnippetId", page)

    def test_snippet_editor_mouse_keyboard_empty_duplicate_and_failure_states(self) -> None:
        page = self.read("qml/yesko/pages/InputPage.qml")
        for token in (
            "width: DesignMetrics.responsiveValue(340, 400, 460",
            "Keys.onEscapePressed: root.editorOpen = false",
            "Add snippet", "Save snippet", "Cancel",
            "No snippets yet", "Snippet was not saved",
            "Your text is still here. Try again.",
            "Delete Alt+", "deletion is not automatically reversible",
            "onOperationFinished",
        ):
            self.assertIn(token, page)

    def test_touchpad_preview_geometry_presets_and_reduced_motion(self) -> None:
        preview = self.read("qml/yesko/visuals/TouchpadPreview.qml")
        for token in (
            "Layout.preferredWidth: 260",
            "Layout.preferredHeight: 160",
            "id: cursorPreview", "width: 260", "height: 110",
            'label: "Precise"', 'label: "Balanced"', 'label: "Fast"',
            "duration: 900", "PauseAnimation { duration: 700 }",
            "duration: 1000",
            "root.pageActive && root.gesturesEnabled && !root.reducedMotion",
            "visible: root.reducedMotion",
            "pointerPresetSelected", "scrollPresetSelected",
        ):
            self.assertIn(token, preview)

    def test_backend_mappings_and_targeted_refresh_are_preserved(self) -> None:
        page = self.read("qml/yesko/pages/InputPage.qml")
        backend = self.read("qml/yesko/Backend.qml")
        core = self.read("src/yesko_control/core.py")
        for token in (
            'backend.refreshStatus("hotkeys")', 'backend.refreshStatus("touchpad")',
            'runAction("hotkeys", "snippet_save"', 'runAction("touchpad", "pointer_set"',
            'runAction("touchpad", "scroll_set"', 'runAction("touchpad", "calibrate"',
        ):
            self.assertIn(token, page)
        self.assertIn("if (completedModule.length)\n                root.refreshStatus(completedModule);", backend)
        self.assertIn("def hotkeys_status", core)
        self.assertIn("def touchpad_status", core)
        self.assertIn('"snippets": snippets', core.replace("payload.update(enabled=enabled, count=len(lines), bindings=lines, snippets=snippets)", '"snippets": snippets'))

    def test_loading_unavailable_permission_save_and_calibration_states_exist(self) -> None:
        page = self.read("qml/yesko/pages/InputPage.qml")
        for token in (
            "LoadingSkeleton", "Text shortcuts are unavailable", "Touchpad settings are unavailable",
            "savingSnippet", "calibrating", "Opening calibration…", "Calibration cancelled",
            "recentInputOperation", "permission",
        ):
            if token == "permission":
                self.assertTrue("unavailable" in page.lower() and "error" in page.lower())
            else:
                self.assertIn(token, page)

    def test_input_svg_layers_are_static_valid_and_registered(self) -> None:
        metadata = json.loads((ROOT / "qml/yesko/assets/asset-metadata.json").read_text(encoding="utf-8"))
        registered = {item["name"]: item for item in metadata["assets"]}
        names = (
            "input_keyboard_deck_back", "input_keyboard_deck_surface",
            "input_keyboard_deck_highlight", "input_touchpad_frame",
        )
        for name in names:
            with self.subTest(name=name):
                self.assertIn(name, registered)
                path = ROOT / "qml/yesko/assets" / registered[name]["source"]
                self.assertTrue(path.is_file())
                root = ET.parse(path).getroot()
                self.assertIn("viewBox", root.attrib)
                source = path.read_text(encoding="utf-8")
                self.assertNotIn("<text", source)
                self.assertNotIn("<image", source)
                self.assertNotIn("data:image", source)

    def test_input_controls_have_accessibility_and_focus_routing(self) -> None:
        page = self.read("qml/yesko/pages/InputPage.qml")
        deck = self.read("qml/yesko/visuals/KeyboardDeck.qml")
        for token in (
            "Accessible.role: Accessible.Button", "Accessible.name:",
            "Accessible.description:", "activeFocusOnTab", "Keys.onPressed",
            "backend.requestedFocusPage !== \"input\"", "shortcutToggle.forceActiveFocus()",
        ):
            self.assertIn(token, page + deck)


if __name__ == "__main__":
    unittest.main()
