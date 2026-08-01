from __future__ import annotations

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class Task05GlobalShellTests(unittest.TestCase):
    def qml(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def test_exact_seven_page_registry(self) -> None:
        registry = self.qml("qml/yesko/PageRegistry.qml")
        for page_id, label in (
            ("home", "Home"), ("input", "Input"), ("media", "Media"),
            ("power", "Power"), ("network", "Network & Security"),
            ("maintenance", "Maintenance"), ("tools", "Tools"),
        ):
            self.assertIn(f'pageId: "{page_id}"', registry)
            self.assertIn(f'label: "{label}"', registry)
        self.assertEqual(registry.count("pageId:"), 7)

    def test_sidebar_is_visual_and_compact_without_permanent_search(self) -> None:
        nav = self.qml("qml/yesko/NavPane.qml")
        self.assertNotIn("SearchBar", nav)
        self.assertNotIn("modelData.description; color", nav)
        for token in (
            "DesignMetrics.sidebarRailWidth", "height: 52", "Layout.preferredWidth: 36",
            "font.pixelSize: DesignMetrics.iconSidebar", "anchors.leftMargin: root.compact ? 10 : 14",
            "spacing: 12", "width: 8; height: 8", "ThemeRoles.selectedGlow",
            "border.width: item.activeFocus ? 2", "Tooltip", "delay: 500",
        ):
            if token == "delay: 500":
                self.assertIn(token, self.qml("qml/yesko/components/Tooltip.qml"))
            else:
                self.assertIn(token, nav)
        self.assertIn("Keys.onPressed", nav)
        self.assertIn("Qt.Key_Up", nav)
        self.assertIn("Qt.Key_Down", nav)
        self.assertIn("Accessible.PageTab", nav)

    def test_header_uses_task_pill_refresh_and_protected_close(self) -> None:
        center = self.qml("qml/yesko/ControlCenter.qml")
        self.assertIn("height: DesignMetrics.headerPreferredHeight", center)
        self.assertIn("TaskPill", center)
        self.assertIn('icon: "refresh"', center)
        self.assertIn('icon: "close"', center)
        self.assertIn("onClicked: root.requestClose()", center)
        self.assertIn("if (backend.busy)", center)
        icon_button = self.qml("qml/yesko/components/VisualIconButton.qml")
        self.assertIn("MotionTokens.pressedScale", icon_button)
        self.assertNotIn("0.8", icon_button)

    def test_task_pill_drawer_lifecycle(self) -> None:
        center = self.qml("qml/yesko/ControlCenter.qml")
        pill = self.qml("qml/yesko/components/TaskPill.qml")
        drawer = self.qml("qml/yesko/components/TaskDrawer.qml")
        self.assertIn("backend.busy ? backend.activeOperation : lastOperation", center)
        self.assertIn("MotionTokens.taskSuccessHold", center)
        self.assertIn('["success", "cancelled"]', center)
        self.assertIn('["success", "warning", "error", "cancelled"]', center)
        self.assertIn("operation?.progressReliable", pill)
        self.assertIn("operation?.stepCount", pill)
        self.assertIn("technicalLog", drawer)
        self.assertIn("operation?.cancellable === true", drawer)
        self.assertIn("dismissRequested", drawer)

    def test_command_palette_searches_actions_and_protects_dangerous_results(self) -> None:
        registry = self.qml("qml/yesko/CommandRegistry.qml")
        center = self.qml("qml/yesko/ControlCenter.qml")
        palette = self.qml("qml/yesko/components/CommandPalette.qml")
        for term in ("Safe 80% battery", "Test DNS", "New download", "Create backup", "Open Codex"):
            self.assertIn(term, registry)
        self.assertIn('dangerous: true', registry)
        self.assertIn('if (command.dangerous === true || command.behavior === "navigate")', center)
        self.assertIn('sequence: "Ctrl+K"', center)
        self.assertIn('sequence: "Ctrl+R"', center)
        self.assertIn("commands.filter", palette)
        self.assertIn("width: Math.min(parent.width - 40, 620)", palette)
        self.assertIn("height: Math.min(520", palette)
        self.assertIn("Layout.preferredHeight: 52", palette)

    def test_page_instances_and_transition_contract_remain(self) -> None:
        pages = self.qml("qml/yesko/Pages.qml")
        self.assertIn("pageCache", pages)
        self.assertNotIn("currentItem.destroy()", pages)
        self.assertIn("MotionTokens.pageOffset", pages)
        self.assertIn("MotionTokens.pagePreferred", pages)
        self.assertIn("pageReduced: 100", self.qml("qml/yesko/design/MotionTokens.qml"))

    def test_all_repository_close_routes_remain_guarded(self) -> None:
        factory = self.qml("qml/yesko/WindowFactory.qml")
        integration = self.qml("qml/yesko/YeskoIntegration.qml")
        center = self.qml("qml/yesko/ControlCenter.qml")
        self.assertIn("activeWindow.requestClose()", factory)
        self.assertIn("WindowFactory.toggle()", integration)
        self.assertIn("WindowFactory.close()", integration)
        self.assertIn("function requestClose(): void", center)


if __name__ == "__main__":
    unittest.main()
