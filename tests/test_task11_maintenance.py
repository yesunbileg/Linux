from __future__ import annotations

import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import _snapshot_status_record, diagnostic_checks_from_output, updates_status
from yesko_control.update import create_snapshot, rollback


class Task11MaintenanceTests(unittest.TestCase):
    def read(self, path: str) -> str:
        return (ROOT / path).read_text(encoding="utf-8")

    def fixture_manifest(self, temp: Path, managed: Path) -> Path:
        shell_root = temp / "shell"
        shell_root.mkdir()
        shell = shell_root / "shell.qml"
        shell.write_text('import "modules/yesko"\nShellRoot { YeskoIntegration {} }\n', encoding="utf-8")
        hypr = temp / "keybinds.conf"
        hypr.write_text("bind = Super, Y, global, caelestia:yesko\n", encoding="utf-8")
        hypr_lua = temp / "keybinds.lua"
        hypr_lua.write_text('hl.bind("SUPER + Y", hl.dsp.global("caelestia:yesko"))\n', encoding="utf-8")
        target = shell_root / "modules" / "yesko"
        target.mkdir(parents=True)
        (target / "YeskoIntegration.qml").write_text("// fixture\n", encoding="utf-8")
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        manifest["integration"].update({
            "qml_target": str(target),
            "shell": str(shell),
            "hyprland": str(hypr),
            "hyprland_lua": str(hypr_lua),
        })
        for relative in manifest["caelestia"]["required_qml"]:
            path = shell_root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// fixture\n", encoding="utf-8")
        manifest["snapshot"]["root"] = str(temp / "snapshots")
        manifest["snapshot"]["paths"] = [str(managed)]
        path = temp / "manifest.json"
        path.write_text(json.dumps(manifest), encoding="utf-8")
        return path

    def test_page_uses_dedicated_visual_stack_without_action_rows(self) -> None:
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        registry = self.read("qml/yesko/PageCompRegistry.qml")
        self.assertIn("Component { UpdatesPage {} }", registry)
        self.assertIn("MaintenanceStack", page)
        self.assertNotIn("ActionRow", page)
        self.assertIn('"Update Caelestia safely"', page)

    def test_exact_layout_stack_geometry_and_six_stages(self) -> None:
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        visual = self.read("qml/yesko/visuals/MaintenanceStack.qml")
        for token in (
            "columns: root.compact ? 1 : 12",
            "Layout.columnSpan: root.compact ? 1 : 7",
            "Layout.columnSpan: root.compact ? 1 : 5",
            "Layout.minimumHeight: 410",
            "DesignMetrics.responsiveValue(410, 500, 580",
            "DesignMetrics.responsiveValue(500, 620, 720",
        ):
            self.assertIn(token, page)
        for token in (
            '["authentication", "snapshot", "preflight", "update", "reapply", "verify"]',
            "380 * geometryScale",
            "64 * geometryScale",
            "20 * geometryScale",
            "5 * geometryScale",
            "16 * geometryScale",
            '"Authorization", "Backup", "Compatibility", "Caelestia", "YESKO", "Verification"',
        ):
            self.assertIn(token, visual)

    def test_stage_states_are_real_and_no_fake_percent(self) -> None:
        backend = self.read("qml/yesko/Backend.qml")
        visual = self.read("qml/yesko/visuals/MaintenanceStack.qml")
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        for token in (
            "operationStageStates",
            'states[event.stage] = eventState === "success"',
            'eventState === "error" || eventState === "incompatible"',
            "stageStates: operationStageStates",
        ):
            self.assertIn(token, backend)
        for state in ("waiting", "running", "success", "warning", "error", "cancelled"):
            self.assertIn(f'"{state}"', visual)
        self.assertIn('"Step " + Number(root.operation.stepIndex', visual)
        self.assertNotIn("Math.round(root.runOperation.progress)", page)

    def test_maintenance_svg_layers_are_valid_registered_and_used(self) -> None:
        names = [
            "maintenance_layer_back", "maintenance_layer_surface", "maintenance_layer_edge",
            "maintenance_layer_highlight", "maintenance_layer_check", "maintenance_layer_warning",
            "maintenance_layer_error", "maintenance_snapshot_card", "maintenance_tool_spark",
        ]
        metadata = json.loads(self.read("qml/yesko/assets/asset-metadata.json"))
        registered = {entry["name"] for entry in metadata["assets"]}
        combined = self.read("qml/yesko/visuals/MaintenanceStack.qml") + self.read("qml/yesko/pages/UpdatesPage.qml")
        for name in names:
            path = ROOT / "qml/yesko/assets/svg/maintenance" / f"{name}.svg"
            self.assertTrue(path.is_file(), name)
            text = path.read_text(encoding="utf-8")
            self.assertIn("viewBox=", text)
            self.assertNotIn("<text", text.lower())
            self.assertNotIn("<image", text.lower())
            self.assertIn(name, registered)
            self.assertIn(name, combined)

    def test_snapshot_status_reports_completeness_and_recorded_size(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw) / "20260801-010203"
            archived = root / "files" / "tmp" / "managed.txt"
            archived.parent.mkdir(parents=True)
            archived.write_text("saved", encoding="utf-8")
            (root / "snapshot.json").write_text(json.dumps({
                "schema": 1,
                "created_at": "2026-08-01T01:02:03+00:00",
                "size_bytes": 5,
                "paths": [{"source": "/tmp/managed.txt", "present": True}],
                "excludes_media_libraries": True,
            }), encoding="utf-8")
            record = _snapshot_status_record(root)
            self.assertTrue(record["complete"])
            self.assertTrue(record["size_reliable"])
            self.assertEqual(record["size_bytes"], 5)
            archived.unlink()
            self.assertFalse(_snapshot_status_record(root)["complete"])

    def test_updates_status_returns_three_cards_but_finds_older_complete_backup(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            managed = temp / "managed.txt"
            managed.write_text("current", encoding="utf-8")
            manifest = self.fixture_manifest(temp, managed)
            snapshot_root = temp / "snapshots"
            for index in range(4):
                snap = snapshot_root / f"20260801-00000{index}"
                snap.mkdir(parents=True)
                meta = {"schema": 1, "created_at": f"2026-08-01T00:00:0{index}+00:00", "paths": [{"source": str(managed), "present": True}]}
                if index == 0:
                    archived = snap / "files" / str(managed).lstrip("/")
                    archived.parent.mkdir(parents=True)
                    archived.write_text("old", encoding="utf-8")
                (snap / "snapshot.json").write_text(json.dumps(meta), encoding="utf-8")
            with patch.dict(os.environ, {"YESKO_CONTROL_MANIFEST": str(manifest)}, clear=False):
                data = updates_status()
            self.assertEqual(len(data["snapshots"]), 3)
            self.assertTrue(data["rollback_available"])
            self.assertTrue(data["last_complete_backup"].endswith("20260801-000000"))

    def test_rollback_preflights_and_creates_safety_snapshot(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            managed = temp / "managed.txt"
            managed.write_text("before", encoding="utf-8")
            manifest = self.fixture_manifest(temp, managed)
            with patch.dict(os.environ, {"YESKO_CONTROL_MANIFEST": str(manifest)}, clear=False):
                source = create_snapshot()
                managed.write_text("damaged", encoding="utf-8")
                result = rollback(str(source))
            self.assertEqual(managed.read_text(encoding="utf-8"), "before")
            self.assertTrue(Path(result["safety_snapshot"]).is_dir())
            self.assertNotEqual(Path(result["safety_snapshot"]), source)

    def test_specific_snapshot_rollback_uses_update_route_and_confirmation(self) -> None:
        backend = self.read("qml/yesko/Backend.qml")
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        for token in (
            'if (moduleName === "updates")',
            "runUpdateConfirmed(actionName, values)",
            'if (values?.snapshot)',
            'command.push("--snapshot", String(values.snapshot))',
        ):
            self.assertIn(token, backend)
        for token in (
            '"updates", "rollback", { snapshot: selectedSnapshot.path }, false',
            '"Current → " + label',
            '"Before restoring, YESKO creates a new safety snapshot of the current state."',
        ):
            self.assertIn(token, page)
        self.assertNotIn('onTapped: root.backend.runUpdateOperation("rollback")', page)

    def test_backup_cards_require_complete_snapshot_and_show_only_safe_metadata(self) -> None:
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        for token in (
            "model: root.snapshots",
            "Layout.preferredHeight: 76",
            "enabled: modelData.complete === true",
            'text: snapshotCard.modelData.complete === true ? "Complete" : "Incomplete"',
            "size_reliable",
            "Selected snapshot path:",
        ):
            self.assertIn(token, page)

    def test_diagnostics_parser_preserves_unreported_as_not_checked(self) -> None:
        checks = diagnostic_checks_from_output(
            "PASS hotkeys\nDNS: warning\nBattery - failed\nTools: ok\nA nice sentence without status"
        )
        self.assertEqual(checks["input"], "pass")
        self.assertEqual(checks["network"], "warning")
        self.assertEqual(checks["power"], "fail")
        self.assertEqual(checks["tools"], "pass")
        self.assertEqual(checks["media"], "not_checked")
        self.assertEqual(checks["maintenance"], "not_checked")

    def test_diagnostics_grid_owner_page_and_no_fake_module_completion(self) -> None:
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        backend = self.read("qml/yesko/Backend.qml")
        for token in (
            '"input", label: "Input"', '"media", label: "Media"', '"power", label: "Power"',
            '"network", label: "Network"', '"maintenance", label: "Integration"',
            '"tools", label: "Tools"', '"core", label: "Core"',
            "nodeSize: 52",
            'runTask("health", "full", {}, "maintenance")',
            "Per-module completion is not shown until the backend reports it",
        ):
            self.assertIn(token, page)
        self.assertIn('health: "maintenance"', backend)
        self.assertIn('final_event["detail"] = {"checks": diagnostic_checks_from_output', self.read("src/yesko_control/core.py"))

    def test_accessibility_error_and_technical_details_contract(self) -> None:
        page = self.read("qml/yesko/pages/UpdatesPage.qml")
        visual = self.read("qml/yesko/visuals/MaintenanceStack.qml")
        for token in (
            "Accessible.role: Accessible.RadioButton",
            "Accessible.onPressAction",
            "Keys.onPressed",
            'title: "Caelestia could not be updated"',
            "A rollback snapshot was created.",
            'title: "Compatibility and technical options"',
            'OutputCard { Layout.fillWidth: true; backend: root.backend; moduleName: "updates"; ownerPage: "maintenance" }',
        ):
            self.assertIn(token, page)
        self.assertIn("Accessible.role: Accessible.StaticText", visual)
        self.assertIn("reducedMotion", visual)
        self.assertIn("pageActive", visual)


if __name__ == "__main__":
    unittest.main()
