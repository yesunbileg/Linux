"""Failure-path regressions from the full architecture audit."""
import io
import json
import os
import sys
import tarfile
import tempfile
import subprocess
import unittest
from pathlib import Path
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "src"))
from yesko_control import core, store, update
from yesko_control.process import CommandResult, OUTPUT_LIMIT, run_command
from yesko_control.errors import ControlError


class RegressionTests(unittest.TestCase):
    def test_metadata_edit_preserves_other_cards_and_rejects_stale_write(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw)
            path = root / "data/other-features.json"
            path.parent.mkdir()
            original = json.dumps({"version": 1, "features": [
                {"key": "one", "title": "custom one"}, {"key": "two", "title": "custom two"}]})
            path.write_text(original)
            params = {"dataset": "features", "key": "one", "expected": original,
                      "value": json.dumps(dict(title="changed", summary="summary", folder="folder", details="details"))}
            with patch.object(store, "project_root", return_value=root):
                result = store.save("save", params)
                saved = path.read_text()
                self.assertEqual(json.loads(saved)["features"][1]["title"], "custom two")
                self.assertEqual(result["content"], saved)
                with self.assertRaises(ControlError):
                    store.save("save", params)
                self.assertEqual(path.read_text(), saved)
            self.assertEqual(path.with_name("other-features.backup.json").read_text(), original)

    def test_notes_edit_keeps_siblings_and_corrupt_data_is_not_replaced(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw); path = root / "data/hotkey-notes.json"; path.parent.mkdir()
            text = json.dumps({"version": 1, "notes": [{"shortcut": "A", "note": "one"}, {"shortcut": "B", "note": "two"}]})
            path.write_text(text)
            with patch.object(store, "project_root", return_value=root):
                store.save("save", {"dataset": "notes", "index": "0", "expected": text,
                                   "value": json.dumps({"shortcut": "C", "note": "changed"})})
                self.assertEqual(json.loads(path.read_text())["notes"][1]["note"], "two")
                path.write_text("broken JSON")
                with self.assertRaises(ControlError):
                    store.save("save", {"dataset": "notes", "index": "-1", "expected": "broken JSON", "value": "{}"})
                self.assertEqual(path.read_text(), "broken JSON")

    def test_filtered_note_index_cannot_overwrite_a_different_raw_entry(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw); path = root / "data/hotkey-notes.json"; path.parent.mkdir()
            original = json.dumps({"version": 1, "notes": [{"note": "incomplete"}, {"shortcut": "B", "note": "visible"}]})
            path.write_text(original)
            with patch.object(store, "project_root", return_value=root), self.assertRaises(ControlError):
                store.save("save", {"dataset": "notes", "index": "0", "expected": original,
                                   "value": json.dumps({"shortcut": "C", "note": "changed"})})
            self.assertEqual(path.read_text(), original)

    def test_hypr_reload_failure_restores_previous_file(self):
        with tempfile.TemporaryDirectory() as raw:
            home = Path(raw); path = home / ".config/caelestia/hypr-user.lua"; path.parent.mkdir(parents=True)
            original = 'accel_profile = "flat", sensitivity = 0.3\n'
            path.write_text(original)
            failed = CommandResult(1, "", "reload failed", 0); passed = CommandResult(0, "", "", 0)
            with patch.object(Path, "home", return_value=home), patch.object(core.shutil, "which", return_value="hyprctl"), \
                 patch.object(core, "run_command", side_effect=[failed, passed, passed, passed]):
                with self.assertRaisesRegex(ControlError, "previous configuration restored"):
                    core._set_pointer_settings("adaptive", 0.6)
            self.assertEqual(path.read_text(), original)

    def test_symlink_archive_cannot_redirect_another_member(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw); source = root / "snapshot"; source.mkdir(); outside = root / "outside"; outside.mkdir()
            with tarfile.open(source / "payload.tar.gz", "w:gz") as archive:
                link = tarfile.TarInfo("files/redirect"); link.type = tarfile.SYMTYPE; link.linkname = str(outside); archive.addfile(link)
                member = tarfile.TarInfo("files/redirect/marker"); member.size = 4; archive.addfile(member, io.BytesIO(b"test"))
            with self.assertRaises(ControlError):
                with update._snapshot_files(source, {"schema": 3}):
                    pass
            self.assertFalse((outside / "marker").exists())

    def test_restore_swap_failure_preserves_both_originals(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw); archived = root / "files"; metadata = {"schema": 3, "paths": []}
            targets = [root / "first", root / "second"]
            for target in targets:
                target.write_text("original")
                member = archived / str(target).lstrip("/"); member.parent.mkdir(parents=True, exist_ok=True); member.write_text("replacement")
                metadata["paths"].append({"source": str(target), "present": True})
            replace = os.replace
            def fail(source, destination):
                if Path(source).name == "new" and Path(destination) == targets[1]:
                    raise OSError("forced second swap failure")
                replace(source, destination)
            with patch.object(update.os, "replace", side_effect=fail), self.assertRaises(OSError):
                update._restore_snapshot_contents(root, metadata)
            self.assertEqual([p.read_text() for p in targets], ["original", "original"])

    def test_touchpad_status_reports_stale_runtime(self):
        with tempfile.TemporaryDirectory() as raw:
            home = Path(raw)
            cfg = home / ".config/caelestia/hypr-user.lua"
            cfg.parent.mkdir(parents=True)
            cfg.write_text("input = {}")
            results = [CommandResult(0, '{"ok":true,"shortcut":"ALT+T"}', "", 0),
                       CommandResult(1, "", "FAIL: stale binary", 0)]
            with patch.object(core.Path, "home", return_value=home), \
                 patch.object(core, "run_command", side_effect=results):
                result = core.touchpad_status()
            self.assertEqual(result["health"], "fail")
            self.assertIs(result["four_finger_tap"]["runtime_matches"], False)

    def test_network_status_does_not_claim_resolution_verified(self):
        with patch.object(core, "run_command", return_value=CommandResult(0, "Managed: enabled\nsystemd-resolved: inactive", "", 0)):
            result = core.network_status()
        self.assertNotEqual(result["health"], "pass")
        self.assertIs(result["dns"]["healthy"], False)

    def test_output_is_bounded_and_timeout_kills_descendant(self):
        result = run_command([sys.executable, "-c", "print('x'*1000000)"])
        self.assertTrue(result.ok)
        self.assertLess(len(result.stdout), OUTPUT_LIMIT + 100)
        result = run_command([sys.executable, "-c", "import subprocess,time; subprocess.Popen(['sleep','30']); time.sleep(30)"], timeout=0.1)
        self.assertEqual(result.returncode, 124)

    def test_task_requires_matching_final_response(self):
        source = ROOT.parent / "02-GUI-DESIGN/qml/yesko/TaskProtocol.js"
        code = source.read_text().replace(".pragma library", "") + """
const cases = [finish({}, false, 0, 1, 'test'),
    finish({ok:true,requestId:1,state:'success'}, true, 1, 1, 'test'),
    finish({ok:true,requestId:2,state:'success'}, true, 0, 1, 'test')];
if(cases.some(result => result.ok !== false)) process.exit(1);
if(finish({ok:true,requestId:1,state:'success'}, true, 0, 1, 'test').ok !== true) process.exit(2);
"""
        result = subprocess.run(["node", "-e", code], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_interrupted_restore_recovers_on_next_explicit_restore(self):
        with tempfile.TemporaryDirectory() as raw:
            root = Path(raw)
            first, second = root / "one", root / "two"
            for target in (first, second):
                target.write_text("original")
                archived = root / "files" / str(target).lstrip("/")
                archived.parent.mkdir(parents=True, exist_ok=True)
                archived.write_text("replacement")
            records = [{"source": str(target), "present": True} for target in (first, second)]
            env = dict(os.environ, XDG_STATE_HOME=str(root / "state"),
                       YESKO_SNAPSHOT_PATHS_JSON=json.dumps([str(first), str(second)]))
            code = f"""
import sys, os
from pathlib import Path
sys.path.insert(0, {str(ROOT / 'src')!r})
from yesko_control import update
replace = os.replace
def interrupt(source, target):
    if Path(source).name == 'new' and str(target) == {str(second)!r}:
        os._exit(73)
    replace(source, target)
update.os.replace = interrupt
update._restore_snapshot_contents(Path({str(root)!r}), {{'schema':3,'paths':{records!r}}})
"""
            result = subprocess.run([sys.executable, "-c", code], env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 73, result.stderr)
            self.assertEqual(first.read_text(), "replacement")
            with patch.dict(os.environ, env):
                update._recover_restore_journal()
            self.assertEqual([p.read_text() for p in (first, second)], ["original", "original"])
            self.assertFalse((root / "state/yesko-control/restore-journal.json").exists())

    def test_deferred_metadata_keeps_drafts_and_serializes_sibling_revisions(self):
        source = ROOT.parent / "02-GUI-DESIGN/qml/yesko/MetadataQueue.js"
        code = source.read_text().replace(".pragma library", "") + """
const assert = require('node:assert/strict');
const params = (key, title, expected='original') => ({dataset:'features',key,expected,value:JSON.stringify({title})});
let queue = enqueue({}, 'a', params('a','first draft'));
queue = enqueue(queue, 'a', params('a','latest draft'));
queue = enqueue(queue, 'b', params('b','second card'));
assert.equal(JSON.parse(queue.a.params.value).title, 'latest draft');
assert.equal(nextKey(queue), 'a');
queue = settle(queue, 'a', {ok:true,module:'metadata',dataset:'features',key:'a',content:'after-a'});
assert.equal(queue.a, undefined);
assert.equal(queue.b.params.expected, 'after-a');
queue = enqueue(queue, 'b', params('b','edited after preceding save'));
assert.equal(queue.b.params.expected, 'after-a');
queue = settle(queue, 'b', {ok:false,error:'external file changed'});
assert.equal(nextKey(queue), '');
assert.equal(queue.b.state, 'failed');
assert.equal(JSON.parse(queue.b.params.value).title, 'edited after preceding save');
assert.equal(queue.b.error, 'external file changed');
queue = enqueue(queue, 'b', params('b',''));
assert.equal(queue.b.state, 'invalid');
assert.equal(nextKey(queue), '');
assert.equal(JSON.parse(queue.b.params.value).title, '');
"""
        result = subprocess.run(["node", "-e", code], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
