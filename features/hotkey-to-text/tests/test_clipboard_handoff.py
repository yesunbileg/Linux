import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]


class ClipboardHandoff(unittest.TestCase):
    def exercise_failed_offer(
        self, selected, *, rich=False, replacement_rich=False, cancel=False, types_error=False, empty=False
    ):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            feature = root / ROOT.name
            feature.joinpath("bin").mkdir(parents=True)
            snippets = feature / "config/runtime/snippets"
            snippets.mkdir(parents=True)
            runner = feature / "bin/text-hotkey"
            shutil.copyfile(ROOT / "bin/text-hotkey", runner)
            snippets.joinpath("alt-a.txt").write_text("our snippet")
            helper = root / "01-YESKO-CORE/04-YESKO-RUNTIME/lib/hyprland-session.sh"
            helper.parent.mkdir(parents=True)
            helper.write_text(
                "yesko_load_hyprland_environment(){ return 0; }\n"
                "yesko_runtime_error_log(){ return 0; }\n"
            )
            fake_bin = root / "bin"
            fake_bin.mkdir()
            runtime = root / "runtime"
            runtime.mkdir()
            clipboard, formats, log = (root / name for name in ("clipboard", "formats", "writes"))
            clipboard.write_text("" if empty else "previous clipboard")
            formats.write_text("" if empty else "text/plain\ntext/html\n" if rich else "text/plain\n")
            programs = {
                "hyprctl": """printf '%s\\n' '{"address":"0x123"}'""",
                "ipc": "exit 99",
                "wl-paste": '''
if [[ "$1" == --list-types ]]; then
    [[ "$TEST_TYPES_ERROR" != yes ]] || exit 1
    if [[ ! -s "$TEST_FORMATS" && "$TEST_EMPTY" == yes ]]; then
        printf 'Nothing is copied\n' >&2
        exit 1
    fi
    cat "$TEST_FORMATS"
else cat "$TEST_CLIPBOARD"; fi
''',
                "wl-copy": '''
printf 'offer\n' >>"$TEST_WRITES"
if [[ "$1" == --clear ]]; then
    : >"$TEST_CLIPBOARD"
    : >"$TEST_FORMATS"
    exit 0
fi
if [[ "$1" == --foreground ]]; then
    cat >"$TEST_CLIPBOARD"
    printf 'text/plain;charset=utf-8\n' >"$TEST_FORMATS"
    if [[ -n "$TEST_NEW" ]]; then printf '%s' "$TEST_NEW" >"$TEST_CLIPBOARD"; fi
    if [[ "$TEST_REPLACEMENT_RICH" == yes ]]; then printf 'text/html\n' >>"$TEST_FORMATS"; fi
    if [[ "$TEST_CANCEL" == yes ]]; then
        touch "$XDG_RUNTIME_DIR/selection-offered"
        exec sleep 6
    fi
    exit 1
fi
cat >"$TEST_CLIPBOARD"
''',
            }
            for name, code in programs.items():
                program = fake_bin / name
                program.write_text("#!/usr/bin/env bash\n" + code)
                program.chmod(0o700)
            env = {
                **os.environ,
                "HOME": directory,
                "PATH": f"{fake_bin}:{os.environ['PATH']}",
                "XDG_RUNTIME_DIR": str(runtime),
                "YESKO_HYPR_IPC_HELPER": str(fake_bin / "ipc"),
                "YESKO_HOTKEY_CHECK_FOCUS": "1",
                "TEST_CLIPBOARD": str(clipboard),
                "TEST_FORMATS": str(formats),
                "TEST_WRITES": str(log),
                "TEST_NEW": selected,
                "TEST_REPLACEMENT_RICH": "yes" if replacement_rich else "no",
                "TEST_CANCEL": "yes" if cancel else "no",
                "TEST_TYPES_ERROR": "yes" if types_error else "no",
                "TEST_EMPTY": "yes" if empty else "no",
            }
            if cancel:
                with subprocess.Popen(
                    ["bash", runner, "alt-a"], env=env,
                    stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                ) as process:
                    try:
                        deadline = time.monotonic() + 3
                        marker = runtime / "selection-offered"
                        while not marker.exists() and time.monotonic() < deadline:
                            time.sleep(.01)
                        self.assertTrue(marker.exists())
                        process.terminate()
                        process.communicate(timeout=5)
                        self.assertFalse((runtime / "text-hotkey-clipboard-transaction").exists())
                        result = process
                    finally:
                        if process.poll() is None: process.kill()
            else:
                result = subprocess.run(
                    ["bash", runner, "alt-a"], env=env, capture_output=True, timeout=5
                )
            return result.returncode, clipboard.read_text(), log.read_text().count("offer") if log.exists() else 0

    def test_failed_offer_restores_owned_selection(self):
        status, contents, offered = self.exercise_failed_offer("")
        self.assertEqual(status, 68)
        self.assertTrue(offered)
        self.assertEqual(contents, "previous clipboard")

    def test_failed_offer_does_not_restore_over_new_selection(self):
        status, contents, offered = self.exercise_failed_offer("copied in another app")
        self.assertEqual(status, 68)
        self.assertTrue(offered)
        self.assertEqual(contents, "copied in another app")

    def test_new_rich_selection_with_same_plain_bytes_is_not_replaced(self):
        status, contents, offers = self.exercise_failed_offer("", replacement_rich=True)
        self.assertEqual(status, 68)
        self.assertEqual(contents, "our snippet")
        self.assertEqual(offers, 1, "do not replace the newer rich clipboard")

    def test_refuses_lossy_rich_clipboard_swap_before_offer(self):
        status, contents, offered = self.exercise_failed_offer("", rich=True)
        self.assertEqual(status, 67)
        self.assertFalse(offered)
        self.assertEqual(contents, "previous clipboard")


    def test_sigterm_restores_own_offer_and_exits(self):
        status, contents, offers = self.exercise_failed_offer("", cancel=True)
        self.assertEqual(status, 143)
        self.assertEqual(contents, "previous clipboard")
        self.assertEqual(offers, 2)

    def test_unknown_clipboard_listing_is_not_treated_as_empty(self):
        status, contents, offers = self.exercise_failed_offer("", types_error=True)
        self.assertEqual(status, 67)
        self.assertEqual(contents, "previous clipboard")
        self.assertEqual(offers, 0)


    def test_confirmed_empty_selection_is_restored_to_empty(self):
        status, contents, offers = self.exercise_failed_offer("", empty=True)
        self.assertEqual((status, contents, offers), (68, "", 2))


if __name__ == "__main__":
    unittest.main()
