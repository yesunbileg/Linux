from __future__ import annotations

import json
import os
import sys
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.update import STOCK_WALLPAPER_FILES, _install_overlay, create_snapshot, reapply, rollback, run_update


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
        hypr_user_lua = temp / "hypr-user.lua"
        hypr_user_lua.write_text(
            'hl.bind("XF86Calculator", hl.dsp.exec_cmd("~/.local/bin/yesko-win-calc"))\n',
            encoding="utf-8",
        )
        manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
        manifest["integration"].update({
            "qml_target": str(shell_root / "modules" / "yesko"),
            "shell": str(shell),
            "hyprland": str(hypr),
            "hyprland_lua": str(hypr_lua),
            "hyprland_user_lua": str(hypr_user_lua),
            "launcher": str(temp / "bin" / "yesko-control"),
            "auth_broker": str(temp / "libexec" / "auth-broker"),
            "project_link": str(temp / "YESKO-CONTROL-CENTER"),
        })
        manifest["commands"]["battery"] = "/usr/bin/true"
        manifest["commands"]["dns"] = "/usr/bin/true"
        for relative in manifest["caelestia"]["required_qml"]:
            path = shell_root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// fixture\n", encoding="utf-8")
        if not compatible:
            (shell_root / manifest["caelestia"]["required_qml"][0]).unlink()
        stock = temp / "stock"
        import shutil
        shutil.copytree(shell_root, stock)
        manifest["caelestia"]["stock_root"] = str(stock)
        for relative in STOCK_WALLPAPER_FILES:
            path = stock / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text("// stock wallpaper fixture\n")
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
            self.assertIn('hl.bind("XF86Calculator", hl.dsp.global("caelestia:yesko"))', lua_text)
            self.assertIn('hl.bind("SUPER + XF86Calculator", hl.dsp.exec_cmd("~/.local/bin/yesko-win-calc"))', lua_text)
            self.assertNotIn("SUPER + Y", lua_text)
            self.assertNotIn("XF86Calculator", (temp / "hypr-user.lua").read_text(encoding="utf-8"))
            self.assertTrue((temp / "libexec" / "auth-broker").is_file())
            self.assertEqual((temp / "libexec" / "auth-broker").stat().st_mode & 0o777, 0o700)
            self.assertEqual((temp / "bin" / "yesko-control").resolve(), ROOT / "bin" / "yesko-control")
            self.assertEqual((temp / "YESKO-CONTROL-CENTER").resolve(), ROOT.parent.parent)

    def test_overlay_install_restores_previous_copy_when_swap_fails(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            source = temp / "source"
            target = temp / "target"
            source.mkdir()
            target.mkdir()
            (source / "YeskoIntegration.qml").write_text("new\n", encoding="utf-8")
            (target / "YeskoIntegration.qml").write_text("old\n", encoding="utf-8")
            real_replace = os.replace
            swaps = 0

            def fail_new_overlay(source_path: object, target_path: object) -> None:
                nonlocal swaps
                swaps += 1
                if swaps == 2:
                    raise OSError("simulated overlay swap failure")
                real_replace(source_path, target_path)

            with patch("yesko_control.update.os.replace", side_effect=fail_new_overlay):
                with self.assertRaises(OSError):
                    _install_overlay(source, target)
            self.assertEqual((target / "YeskoIntegration.qml").read_text(encoding="utf-8"), "old\n")

    def test_reapply_preserves_unrelated_local_media(self) -> None:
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
            custom_media = local / "modules/dashboard/Media.qml"
            custom_media.parent.mkdir(parents=True, exist_ok=True)
            custom_media.write_text("custom local media\n")
            legacy = local / "services" / "FloatingLyrics.qml"
            legacy.parent.mkdir(parents=True, exist_ok=True)
            legacy.write_text("legacy\n", encoding="utf-8")
            manifest["caelestia"]["stock_root"] = str(stock)
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            with patch.dict(os.environ, {"HOME": str(temp), "YESKO_CONTROL_MANIFEST": str(manifest_path)}, clear=False):
                result = reapply()
            self.assertEqual(result["wallpaper_owner"], "stock-caelestia")
            self.assertEqual((local / "modules/dashboard/Media.qml").read_text(encoding="utf-8"), "custom local media\n")
            self.assertTrue(legacy.exists())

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
            self.assertEqual(metadata["schema"], 4)
            self.assertEqual(metadata["storage"], "inert-tar-gzip-v1")
            self.assertTrue((Path(events[-1]["snapshot"]) / "payload.tar.gz").is_file())
            self.assertFalse((Path(events[-1]["snapshot"]) / "files").exists())
            self.assertIn("category_summary", metadata)
            self.assertTrue((temp / "shell" / "modules" / "yesko" / "YeskoIntegration.qml").is_file())


    def test_snapshot_keeps_symlinks_inert_and_restores_exact_link(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            source = temp / "source"
            source.mkdir()
            (source / "real.txt").write_text("original\n", encoding="utf-8")
            link = source / "current-link"
            link.symlink_to("real.txt")

            env = {
                "YESKO_SNAPSHOT_ROOT": str(temp / "snapshots"),
                "YESKO_SNAPSHOT_PATHS_JSON": json.dumps([str(source)]),
            }

            with patch.dict(os.environ, env, clear=False):
                snapshot = create_snapshot()

                self.assertFalse(any(path.is_symlink() for path in snapshot.rglob("*")))

                payload = snapshot / "payload.tar.gz"
                member_name = "files/" + str(link).lstrip("/")
                with tarfile.open(payload, "r:gz") as archive:
                    member = archive.getmember(member_name)
                    self.assertTrue(member.issym())
                    self.assertEqual(member.linkname, "real.txt")

                link.unlink()
                (source / "changed.txt").write_text("changed\n", encoding="utf-8")
                link.symlink_to("changed.txt")

                result = rollback(str(snapshot))

            self.assertTrue(result["ok"])
            self.assertTrue(link.is_symlink())
            self.assertEqual(os.readlink(link), "real.txt")


    def test_new_stock_incompatibility_stops_before_live_rebuild_or_reapply(self) -> None:
        with tempfile.TemporaryDirectory() as raw:
            temp = Path(raw)
            manifest_path, _ = self.fixture(temp)
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            apply_marker = temp / "wallpaper-apply-ran"
            update_marker = temp / "package-update-ran"
            wallpaper = temp / "wallpaper-tool"
            wallpaper.write_text(
                "#!/bin/sh\n"
                "if [ \"$1\" = \"--check\" ]; then exit 9; fi\n"
                f"touch {str(apply_marker)!r}\n",
                encoding="utf-8",
            )
            wallpaper.chmod(0o755)
            (temp / "stock" / "modules/nexus/Nexus.qml").unlink()
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            shell = temp / "shell" / "shell.qml"
            before_shell = shell.read_text(encoding="utf-8")
            env = {
                "HOME": str(temp),
                "YESKO_CONTROL_MANIFEST": str(manifest_path),
                "YESKO_SKIP_AUTH": "1",
                "YESKO_UPDATE_COMMAND_JSON": json.dumps([sys.executable, "-c", f"open({str(update_marker)!r},'w').write('updated')"]),
            }
            with patch.dict(os.environ, env, clear=False):
                events = list(run_update(auth_stdin=False))
            self.assertEqual(events[-1]["stage"], "stock-to-local-rebuild-check")
            self.assertEqual(events[-1]["state"], "incompatible")
            self.assertTrue(events[-1]["rollback_available"])
            self.assertTrue(update_marker.exists())
            self.assertFalse(apply_marker.exists())
            self.assertEqual(shell.read_text(encoding="utf-8"), before_shell)
            self.assertFalse((temp / "shell" / "modules" / "yesko").exists())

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
