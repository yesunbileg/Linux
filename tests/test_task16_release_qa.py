from __future__ import annotations

import json
import unittest
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from analyze_qml_references import analyse
from validate_package import validate as validate_package
from validate_qml_imports import validate as validate_imports


class Task16ReleaseQATests(unittest.TestCase):
    def test_local_qml_imports_and_seven_page_registry_are_valid(self) -> None:
        result = validate_imports()
        self.assertTrue(result["ok"], result["errors"])
        self.assertEqual(result["registryPages"], [
            "OverviewPage", "InputPage", "MediaPage", "PowerPage",
            "NetworkSecurityPage", "UpdatesPage", "ToolsPage",
        ])
        self.assertEqual(result["qmlFileCount"], 61)

    def test_package_source_tree_is_complete_and_cli_loads(self) -> None:
        result = validate_package(ROOT)
        self.assertTrue(result["ok"], result["errors"])
        self.assertEqual(result["cliHelp"]["returncode"], 0)
        self.assertGreaterEqual(result["svgCount"], 43)
        self.assertGreaterEqual(result["testFileCount"], 18)

    def test_static_reachability_keeps_all_active_pages_reachable(self) -> None:
        result = analyse()
        reachable = set(result["reachable"])
        for component in (
            "OverviewPage", "InputPage", "MediaPage", "PowerPage",
            "NetworkSecurityPage", "UpdatesPage", "ToolsPage",
        ):
            self.assertIn(component, reachable)
        candidates = {item["component"] for item in result["unreachableCandidates"]}
        retained = {item["component"] for item in result["intentionallyRetained"]}
        self.assertFalse(candidates)
        self.assertTrue({"AuthSheet", "ConfirmSheet", "FocusRing", "ResponsiveGrid"}.issubset(retained))
        self.assertNotIn("DownloadsPage", {path.stem for path in (ROOT / "qml/yesko/pages").glob("*.qml")})
        self.assertNotIn("OverviewPage", candidates)

    def test_layout_contract_evidence_has_all_required_dimensions_themes_and_states(self) -> None:
        evidence = ROOT / "docs/yesko-ui/evidence/task16-layout-contracts"
        manifest = json.loads((evidence / "manifest.json").read_text(encoding="utf-8"))
        self.assertEqual(manifest["count"], 70)
        self.assertIn("NOT live Qt/QML screenshots", manifest["notice"])
        entries = manifest["entries"]
        pages = {item["page"] for item in entries}
        self.assertEqual(len(pages), 7)
        for page in pages:
            page_entries = [item for item in entries if item["page"] == page]
            for viewport in ("compact", "preferred", "wide"):
                for theme in ("dark", "light"):
                    self.assertTrue(any(item["viewport"] == viewport and item["theme"] == theme and item["state"] == "normal" for item in page_entries))
            for state in ("loading", "warning", "error"):
                self.assertTrue(any(item["viewport"] == "preferred" and item["theme"] == "dark" and item["state"] == state for item in page_entries))
            self.assertTrue(any(item["viewport"] == "preferred@2x" for item in page_entries))
        for item in entries:
            self.assertFalse(item["liveQml"])
            self.assertTrue((evidence / item["file"]).is_file())

    def test_all_fifteen_user_journeys_are_documented_without_fake_live_passes(self) -> None:
        text = (ROOT / "docs/yesko-ui/USER_JOURNEY_MATRIX.md").read_text(encoding="utf-8")
        for number in range(1, 16):
            self.assertIn(f"J{number:02d}", text)
        self.assertIn("Live pending", text)
        self.assertIn("None is claimed as a complete hardware/runtime journey", text)

    def test_p0_p1_and_environment_blockers_are_explicit(self) -> None:
        text = (ROOT / "docs/yesko-ui/KNOWN_RISKS.md").read_text(encoding="utf-8")
        self.assertIn("Known P0 defects", text)
        self.assertIn("Known P1 defects", text)
        self.assertIn("None known in the computer-independent test scope", text)
        for blocker in ("Quickshell", "qmllint", "battery", "touchpad"):
            self.assertIn(blocker, text)

    def test_required_cross_task_test_modules_exist(self) -> None:
        required = [
            "test_task02_safety_state.py", "test_task05_global_shell.py",
            "test_task08_media_page.py", "test_task09_power_page.py",
            "test_task10_network_security.py", "test_task11_maintenance.py",
            "test_task12_tools.py", "test_task14_motion_accessibility.py",
            "test_task15_normalization_errors.py",
        ]
        for name in required:
            self.assertTrue((ROOT / "tests" / name).is_file(), name)

    def test_layout_generator_is_honest_about_non_live_evidence(self) -> None:
        source = (ROOT / "tools/generate_static_layout_evidence.py").read_text(encoding="utf-8")
        self.assertIn("NOT LIVE QML", source)
        self.assertIn('"liveQml":False', source)
        readme = (ROOT / "docs/yesko-ui/evidence/task16-layout-contracts/README.md").read_text(encoding="utf-8")
        self.assertIn("not visual-regression screenshots", readme)


if __name__ == "__main__":
    unittest.main()
