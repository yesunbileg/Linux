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

from yesko_control.update import create_snapshot, preflight, reapply, rollback, run_update


class UpdateWorkflowTests(unittest.TestCase):
    def fixture(self, temp: Path, *, compatible: bool = True) -> tuple[Path, Path]:
        shell_root = temp / "shell"
        shell_root.mkdir()
        shell = shell_root / "shell.qml"
        shell.write_text('import "modules/lock"\nShellRoot {\n    BatteryMonitor {}\n}\n', encoding="utf-8")
        hypr = temp / "keybinds.conf"
        hypr.write_text("submap = global\n", encoding="utf-8")
        hypr_lua = temp / "keybinds.lua"
        hypr_lua.write_text('local fn   = require("hyprland.functions")\n', encoding="utf-8")
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        manifest["integration"].update({
            "qml_target": str(shell_root / "modules" / "yesko"),
            "shell": str(shell),
            "hyprland": str(hypr),
            "hyprland_lua": str(hypr_lua),
        })
        for relative in manifest["caelestia"]["required_qml"]:
            path = shell_root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// fixture\n", encoding="utf-8")
        if not compatible:
            (shell_root / manifest["caelestia"]["required_qml"][0]).unlink()
        data = temp / "managed.txt"
        data.write_text("before\n", encoding="utf-8")
        manifest["snapshot"]["root"] = str(temp / "snapshots")
        manifest["snapshot"]["paths"] = [str(data)]
        manifest_path = temp / "manifest.json"
        manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
        return manifest_path, data

    def test_reapply_is_idempotent_and_singleton_markers_do_not_duplicate(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            manifest, _ = self.fixture(temp)
            with patch.dict(os.environ, {
                "HOME": str(temp),
                "YESKO_CONTROL_MANIFEST": str(manifest),
            }, clear=False):
                self.assertTrue(reapply()["ok"])
                self.assertTrue(reapply()["ok"])
            shell_text = (temp / "shell" / "shell.qml").read_text(encoding="utf-8")
            lua_text = (temp / "keybinds.lua").read_text(encoding="utf-8")
            self.assertEqual(shell_text.count("YeskoIntegration {}"), 1)
            self.assertEqual(lua_text.count("caelestia:yesko"), 1)

    def test_reapply_restores_stock_media_and_removes_legacy_lyrics_patch(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            manifest_path, _ = self.fixture(temp)
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            stock = temp / "stock"
            for relative in (
                "modules/dashboard/Media.qml",
                "modules/dashboard/media/LyricsAndSelector.qml",
                "modules/dashboard/media/LyricList.qml",
                "modules/drawers/Interactions.qml",
                "modules/drawers/Panels.qml",
                "modules/drawers/Regions.qml",
            ):
                path = stock / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text("stock\n", encoding="utf-8")
            local = temp / "shell"
            legacy = local / "services" / "FloatingLyrics.qml"
            legacy.parent.mkdir(parents=True, exist_ok=True)
            legacy.write_text("legacy\n", encoding="utf-8")
            manifest["caelestia"]["stock_root"] = str(stock)
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            with patch.dict(os.environ, {"HOME": str(temp), "YESKO_CONTROL_MANIFEST": str(manifest_path)}, clear=False):
                result = reapply()
            self.assertEqual(result["stock_media"]["removed"], ["services/FloatingLyrics.qml"])
            self.assertEqual((local / "modules/dashboard/Media.qml").read_text(encoding="utf-8"), "stock\n")
            self.assertFalse(legacy.exists())

    def test_successful_fake_update_snapshots_reapplies_and_verifies(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            manifest, _ = self.fixture(temp)
            env = {
                "HOME": str(temp),
                "YESKO_CONTROL_MANIFEST": str(manifest),
                "YESKO_SKIP_AUTH": "1",
                "YESKO_UPDATE_COMMAND_JSON": json.dumps([sys.executable, "-c", "print('fake package update')"]),
            }
            with patch.dict(os.environ, env, clear=False):
                events = list(run_update(auth_stdin=False))
            self.assertEqual(events[-1]["state"], "success")
            self.assertTrue(Path(events[-1]["snapshot"]).is_dir())
            metadata = json.loads((Path(events[-1]["snapshot"]) / "snapshot.json").read_text(encoding="utf-8"))
            self.assertEqual(metadata["schema"], 2)
            self.assertIn("category_summary", metadata)
            self.assertTrue((temp / "shell" / "modules" / "yesko" / "YeskoIntegration.qml").is_file())

    def test_incompatibility_stops_before_package_update(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            manifest, _ = self.fixture(temp, compatible=False)
            marker = temp / "should-not-run"
            env = {
                "HOME": str(temp),
                "YESKO_CONTROL_MANIFEST": str(manifest),
                "YESKO_SKIP_AUTH": "1",
                "YESKO_UPDATE_COMMAND_JSON": json.dumps([sys.executable, "-c", f"open({str(marker)!r},'w').write('bad')"]),
            }
            with patch.dict(os.environ, env, clear=False):
                events = list(run_update(auth_stdin=False))
            self.assertEqual(events[-1]["state"], "incompatible")
            self.assertTrue(events[-1]["rollback_available"])
            self.assertFalse(marker.exists())

    def test_partial_failure_offers_rollback_and_restore_works(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            manifest, data = self.fixture(temp)
            env = {
                "HOME": str(temp),
                "YESKO_CONTROL_MANIFEST": str(manifest),
                "YESKO_SKIP_AUTH": "1",
                "YESKO_UPDATE_COMMAND_JSON": json.dumps([sys.executable, "-c", "raise SystemExit(7)"]),
            }
            with patch.dict(os.environ, env, clear=False):
                events = list(run_update(auth_stdin=False))
                data.write_text("damaged\n", encoding="utf-8")
                restored = rollback(events[-1]["snapshot"])
            self.assertEqual(events[-1]["state"], "error")
            self.assertTrue(events[-1]["rollback_available"])
            self.assertTrue(restored["ok"])
            self.assertEqual(data.read_text(encoding="utf-8"), "before\n")


if __name__ == "__main__":
    unittest.main()
