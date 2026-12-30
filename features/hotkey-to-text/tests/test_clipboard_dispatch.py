import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest


RUNNER = Path(__file__).resolve().parents[1] / "bin" / "text-hotkey"
SNIPPET = "Сайн байна уу\nsecond line"
OLD = "previous selection"


class ClipboardDispatch(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        feature = self.root / "03-HOTKEY-TO-TEXT"
        (feature / "bin").mkdir(parents=True)
        self.runner = feature / "bin/text-hotkey"
        shutil.copyfile(RUNNER, self.runner)
        snippets = feature / "config/runtime/snippets"
        snippets.mkdir(parents=True)
        (snippets / "alt-a.txt").write_text(SNIPPET)
        (snippets / "alt-b.txt").write_text("other snippet")
        helper = self.root / "01-YESKO-CORE/04-YESKO-RUNTIME/lib/hyprland-session.sh"
        helper.parent.mkdir(parents=True)
        helper.write_text("yesko_load_hyprland_environment(){ return 0; }\n"
                          "yesko_runtime_error_log(){ return 0; }\n")
        self.commands = self.root / "bin"
        self.commands.mkdir()
        self.runtime = self.root / "runtime"
        self.runtime.mkdir()
        (self.root / "clipboard").write_text(OLD)
        (self.root / "types").write_text("text/plain\n")
        self.stub("wl-paste", """
if [[ "$1" == --list-types ]]; then
    if [[ "$TEST_CASE" == lock && "$TEST_ACTOR" == B ]]; then touch "$TEST_ROOT/second-entered"; fi
    cat "$TEST_ROOT/types"
else
    cat "$TEST_ROOT/clipboard"
fi
""")
        self.stub("wl-copy", """
if [[ "$1" == --foreground ]]; then
    if [[ "$TEST_CASE" == delayed ]]; then sleep .35; fi
    cat > "$TEST_ROOT/clipboard"
    printf 'text/plain;charset=utf-8\n' > "$TEST_ROOT/types"
    until [[ -f "$TEST_ROOT/dispatched" ]]; do sleep .01; done
    if [[ "$TEST_CASE" != no-transfer ]]; then
        printf 'zwlr_data_control_source_v1@22.send("text/plain;charset=utf-8", fd 12)\n' >&2
    fi
    exec sleep 8
fi
if [[ "$1" == --clear ]]; then : > "$TEST_ROOT/clipboard"; : > "$TEST_ROOT/types"; exit 0; fi
cat > "$TEST_ROOT/clipboard"
printf '%s\n' "$2" > "$TEST_ROOT/types"
if [[ "$TEST_CASE" == detached ]]; then sleep 4 </dev/null >/dev/null 2>&1 & fi
""")
        self.stub("ipc", """
if [[ "$TEST_CASE" == late-reader ]]; then
    (sleep .15; cp "$TEST_ROOT/clipboard" "$TEST_ROOT/received") >/dev/null 2>&1 &
elif [[ "$TEST_CASE" != no-transfer ]]; then
    cp "$TEST_ROOT/clipboard" "$TEST_ROOT/received"
fi
touch "$TEST_ROOT/dispatched"
""")
        self.stub("mkdir", """
/usr/bin/mkdir "$@"
if [[ "$TEST_CASE" == lock && "$TEST_ACTOR" == A && "$1" == */text-hotkey-clipboard-transaction ]]; then
    touch "$TEST_ROOT/first-created"
    until [[ -f "$TEST_ROOT/release-first" ]]; do sleep .01; done
fi
""")
        self.env = {
            **os.environ, "HOME": str(self.root), "XDG_RUNTIME_DIR": str(self.runtime),
            "PATH": f"{self.commands}:{os.environ['PATH']}",
            "YESKO_HYPR_IPC_HELPER": str(self.commands / "ipc"),
            "TEST_ROOT": str(self.root), "TEST_ACTOR": "A",
        }

    def stub(self, name, content):
        path = self.commands / name
        path.write_text("#!/usr/bin/env bash\nset -eu\n" + content)
        path.chmod(0o700)

    def wait_for(self, name):
        path = self.root / name
        deadline = time.monotonic() + 3
        while not path.exists() and time.monotonic() < deadline:
            time.sleep(.01)
        self.assertTrue(path.exists(), name)
        return path

    def invoke(self, case, key="alt-a", actor="A"):
        return subprocess.run(["bash", self.runner, key],
                              env={**self.env, "TEST_CASE": case, "TEST_ACTOR": actor},
                              capture_output=True, timeout=12)

    def test_waits_for_expected_bytes_before_dispatch(self):
        result = self.invoke("delayed")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.wait_for("received").read_text(), SNIPPET)
        self.assertEqual((self.root / "clipboard").read_text(), OLD)

    def test_background_transfer_does_not_end_the_paste_window_early(self):
        result = self.invoke("late-reader")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(self.wait_for("received").read_text(), SNIPPET)
        self.assertEqual((self.root / "clipboard").read_text(), OLD)

    def test_bounded_wait_never_enters_locked_transaction(self):
        with subprocess.Popen(["bash", self.runner, "alt-a"],
                              env={**self.env, "TEST_CASE": "lock"},
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE) as first:
            try:
                self.wait_for("first-created")
                self.assertFalse((self.runtime / "text-hotkey-clipboard-transaction/pid").exists())
                second = self.invoke("lock", "alt-b", "B")
                self.assertEqual(second.returncode, 75, second.stderr)
                self.assertFalse((self.root / "second-entered").exists())
            finally:
                (self.root / "release-first").touch()
                _, stderr = first.communicate(timeout=6)
            self.assertEqual(first.returncode, 0, stderr)

    def test_native_burst_waits_for_serialized_transactions(self):
        self.stub("native", """
sleep .70
printf 'ignored\nignored\n' >> "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/history-events"
printf 'done\n' >> "$TEST_ROOT/native-results"
""")
        env = {**self.env, "TEST_CASE": "good",
               "YESKO_CLIPBOARD_TRANSACTION_HELPER": str(self.commands / "native")}
        jobs = [subprocess.Popen(["bash", self.runner, "alt-a"], env=env,
                                 stdout=subprocess.PIPE, stderr=subprocess.PIPE)
                for _ in range(9)]
        try:
            results = [job.communicate(timeout=12) for job in jobs]
            self.assertEqual([job.returncode for job in jobs], [0]*len(jobs), results)
            self.assertEqual((self.root / "native-results").read_text().count("done"), 9)
        finally:
            for job in jobs:
                if job.poll() is None:
                    job.kill()
                    job.communicate()

    def test_restore_clipboard_owner_does_not_keep_runner_locked(self):
        self.assertEqual(self.invoke("detached").returncode, 0)
        (self.root / "dispatched").unlink()
        self.assertEqual(self.invoke("good", "alt-b").returncode, 0)
        self.assertEqual(self.wait_for("received").read_text(), "other snippet")

    def test_no_transfer_is_not_reported_as_an_app_result(self):
        result = self.invoke("no-transfer")
        self.assertEqual(result.returncode, 70, result.stderr)
        self.assertIn(b"no clipboard transfer was observed", result.stderr)
        self.assertNotIn(b"the active application did not request", result.stderr)
        self.assertEqual((self.root / "clipboard").read_text(), OLD)


if __name__ == "__main__":
    unittest.main()
