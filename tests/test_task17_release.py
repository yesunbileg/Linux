from __future__ import annotations

import json
import tempfile
import unittest
import zipfile
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from analyze_qml_references import analyse
from build_release import build
from verify_release import extract_with_permissions, verify


class Task17FinalReleaseTests(unittest.TestCase):
    def test_verified_legacy_qml_is_removed(self) -> None:
        removed = (
            "qml/yesko/pages/DownloadsPage.qml",
            "qml/yesko/pages/HealthPage.qml",
            "qml/yesko/pages/ModulePage.qml",
            "qml/yesko/components/ActionRow.qml",
        )
        for relative in removed:
            self.assertFalse((ROOT / relative).exists(), relative)
        registry = (ROOT / "qml/yesko/PageCompRegistry.qml").read_text(encoding="utf-8")
        self.assertEqual(registry.count("Component {"), 7)

    def test_reachability_has_no_unreviewed_cleanup_candidates(self) -> None:
        result = analyse()
        self.assertEqual(result["unreachableCandidates"], [])
        retained = {item["component"] for item in result["intentionallyRetained"]}
        self.assertEqual(retained, {"AuthSheet", "ConfirmSheet", "FocusRing", "ResponsiveGrid"})
        self.assertEqual(len(result["previewHarnesses"]), 3)

    def test_final_documentation_is_present_and_honest(self) -> None:
        required = (
            "README.md",
            "docs/yesko-ui/INSTALL_AND_RUN.md",
            "docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md",
            "docs/yesko-ui/REQUIREMENT_COMPLIANCE_MATRIX.md",
            "docs/yesko-ui/MASTER_BLUEPRINT_SOURCE.md",
            "docs/yesko-ui/KNOWN_RISKS.md",
        )
        for relative in required:
            self.assertTrue((ROOT / relative).is_file(), relative)
        readme = (ROOT / "README.md").read_text(encoding="utf-8")
        self.assertNotIn("Closing the window terminates any transient runner", readme)
        self.assertIn("guarded close flow", readme)
        live = (ROOT / "docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md").read_text(encoding="utf-8")
        self.assertIn("qmllint", live)
        self.assertIn("Battery", live)

    def test_compliance_matrix_classifies_every_requirement(self) -> None:
        matrix = (ROOT / "docs/yesko-ui/REQUIREMENT_COMPLIANCE_MATRIX.md").read_text(encoding="utf-8")
        self.assertIn("Total substantive requirements audited: **167**", matrix)
        for status in ("Complete", "Partially complete", "Intentionally changed", "Blocked with evidence", "Not applicable"):
            self.assertIn(status, matrix)
        self.assertIn("Live visual-regression screenshots", matrix)
        self.assertIn("Real hardware/service end-to-end journeys", matrix)

    def test_release_builder_excludes_caches_checkpoints_and_compiled_broker(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            output = temp_path / "final.zip"
            result = build(ROOT, temp_path / "stage", output)
            self.assertTrue(output.is_file())
            self.assertGreater(result["fileCount"], 100)
            with zipfile.ZipFile(output) as archive:
                names = archive.namelist()
            forbidden = ("/__pycache__/", "/artifacts/", "/checkpoints/", ".pyc")
            for token in forbidden:
                self.assertFalse(any(token in name for name in names), token)
            self.assertFalse(any(name.endswith("/libexec/yesko-auth-broker") for name in names))
            self.assertTrue(any(name.endswith("/libexec/yesko-auth-broker.c") for name in names))
            self.assertTrue(any(name.endswith("RELEASE_MANIFEST.json") for name in names))
            self.assertTrue(any(name.endswith("CHECKSUMS.sha256") for name in names))


    def test_release_extraction_restores_executable_launcher_mode(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            output = temp_path / "final.zip"
            build(ROOT, temp_path / "stage", output)
            extracted = temp_path / "extracted"
            with zipfile.ZipFile(output) as archive:
                extract_with_permissions(archive, extracted)
            launcher = extracted / "YESKO-CONTROL-CENTER/bin/yesko-control"
            self.assertTrue(launcher.is_file())
            self.assertTrue(launcher.stat().st_mode & 0o111)

    def test_release_verifier_checks_archive_and_extracted_package(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            output = temp_path / "final.zip"
            # Temporary test fixtures do not yet contain Task 17 reports; create minimal
            # files so this unit test exercises the final verifier contract itself.
            report = ROOT / "docs/yesko-ui/task-reports/TASK_17_RESULT.md"
            final = ROOT / "docs/yesko-ui/FINAL_IMPLEMENTATION_REPORT.md"
            created = []
            for path in (report, final):
                if not path.exists():
                    path.parent.mkdir(parents=True, exist_ok=True)
                    path.write_text("Temporary release-verifier fixture.\n", encoding="utf-8")
                    created.append(path)
            try:
                build(ROOT, temp_path / "stage", output)
                result = verify(output, run_tests=False)
                self.assertTrue(result["ok"], result["errors"])
                self.assertEqual(len(result["checks"]), 4)
            finally:
                for path in created:
                    path.unlink(missing_ok=True)

    def test_task_reports_one_through_sixteen_exist_before_finalization(self) -> None:
        for number in range(1, 17):
            self.assertTrue((ROOT / f"docs/yesko-ui/task-reports/TASK_{number:02d}_RESULT.md").is_file())


if __name__ == "__main__":
    unittest.main()
