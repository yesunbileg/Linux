"""Run the installed menu in a PTY while a controlled phone window stays open."""
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time
import unittest


@unittest.skipUnless(shutil.which("tmux"), "tmux is required for terminal interaction")
class LifecycleTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix="phone-lifecycle-")
        self.root = Path(self.tmp.name)
        self.socket = str(self.root / "tmux.sock")
        self.addCleanup(self.cleanup)
        source = Path(__file__).resolve().parents[1]
        shutil.copytree(source / "bin", self.root / "feature/bin")
        shutil.copytree(source / "lib", self.root / "feature/lib")
        fake = self.root / "tools"
        fake.mkdir()
        for name in ("adb", "scrcpy"):
            target = fake / name
            target.write_text('''#!/usr/bin/python3
import json, os, pathlib, sys, time
root = pathlib.Path(os.environ['PHONE_LIFECYCLE_ROOT'])
if pathlib.Path(sys.argv[0]).name == 'adb':
    if sys.argv[1:] == ['devices','-l']:
        print('List of devices attached\\nusb-one device usb:1-1 model:Test_Phone')
    elif sys.argv[-1:] == ['get-state']: print('device')
else:
    with (root/'started').open('a') as f: f.write(str(os.getpid())+'\\n')
    if os.environ.get('PHONE_TEST_FAILED_START'):
        time.sleep(1)
        print('mirror could not initialize audio', file=sys.stderr, flush=True)
        sys.exit(7)
    print('INFO: Texture: 1200x800', flush=True)
    print('SESSION_OUTPUT_MUST_NOT_CORRUPT_MENU', flush=True)
    while not (root/'finish').exists(): time.sleep(.05)
    print('test connection lost', file=sys.stderr, flush=True)
    sys.exit(7)
''')
            target.chmod(0o755)
        environment = os.environ.copy()
        environment.update(PATH=f"{fake}:/usr/bin:/bin", PHONE_LIFECYCLE_ROOT=str(self.root),
                           XDG_STATE_HOME=str(self.root), XDG_CACHE_HOME=str(self.root))
        self.environment = environment
        self.tm("new-session", "-d", "-s", "qa", "-x", "100", "-y", "28",
                "bash --noprofile --norc", env=environment)

    def tm(self, *args, **kwargs):
        return subprocess.run(["tmux", "-S", self.socket, *args], text=True,
                              capture_output=True, check=True, **kwargs).stdout

    def keys(self, *keys):
        self.tm("send-keys", "-t", "qa", *keys)

    def screen(self):
        return self.tm("capture-pane", "-p", "-t", "qa")

    def wait(self, predicate, message):
        end = time.monotonic() + 5
        while time.monotonic() < end:
            if predicate():
                return
            time.sleep(.05)
        self.fail(message + "\n" + self.screen())

    def start(self):
        self.keys(str(self.root / "feature/bin/phone"), "Enter")

    def cleanup(self):
        subprocess.run(["tmux", "-S", self.socket, "kill-server"], capture_output=True)
        started = self.root / "started"
        if started.exists():
            for pid in started.read_text().splitlines():
                try:
                    os.kill(int(pid), signal.SIGTERM)
                except ProcessLookupError:
                    pass
        self.tmp.cleanup()

    def test_custom_remains_interactive_during_and_after_session(self):
        self.start()
        self.wait(lambda: "ӨӨРИЙН ТОХИРГОО" in self.screen(), "Custom did not open")
        self.keys("End", "Enter")
        self.wait(lambda: (self.root / "started").exists(), "scrcpy did not start")
        time.sleep(.2)
        self.assertIn("ӨӨРИЙН ТОХИРГОО", self.screen(), "Run closed the menu")
        self.assertNotIn("SESSION_OUTPUT_MUST_NOT_CORRUPT_MENU", self.screen())
        self.keys("Home", "Right")
        self.wait(lambda: "‹ Wi-Fi ›" in self.screen(), "Menu blocked while window open")
        self.keys("Left", "End", "Enter")
        time.sleep(.2)
        self.assertEqual(len((self.root / "started").read_text().splitlines()), 1)
        (self.root / "finish").touch()
        self.wait(lambda: "код 7" in self.screen(), "Failure status was hidden")
        self.assertIn("ӨӨРИЙН ТОХИРГОО", self.screen())
        self.keys("Escape")
        self.wait(lambda: "bash-" in self.screen(), "Explicit exit did not restore shell")

    def test_gui_helper_reports_delayed_initialization_failure(self):
        result = subprocess.run(
            [str(self.root / "feature/bin/phone-control"), "run", "--connection", "USB", "--serial", "usb-one"],
            env={**self.environment, "PHONE_TEST_FAILED_START": "1"}, text=True, capture_output=True, timeout=5,
        )
        self.assertEqual(result.returncode, 1, result.stdout)
        self.assertIn("mirror could not initialize audio", result.stdout)

    def test_gui_helper_waits_for_first_video_frame(self):
        result = subprocess.run(
            [str(self.root / "feature/bin/phone-control"), "run", "--connection", "USB", "--serial", "usb-one"],
            env=self.environment, text=True, capture_output=True, timeout=5,
        )
        self.assertEqual(result.returncode, 0, result.stdout)
        self.assertIn("Phone screen is ready.", result.stdout)
        self.assertTrue((self.root / "started").exists())

    def test_phone_opens_custom_directly(self):
        self.start()
        self.wait(lambda: "ӨӨРИЙН ТОХИРГОО" in self.screen(), "Custom did not open")
        self.assertNotIn("ХОЛБОЛТЫН ГОРИМ", self.screen())
        self.assertNotIn("7  Custom", self.screen())

    def test_explicit_menu_exit_leaves_phone_session_running(self):
        self.start()
        self.wait(lambda: "ӨӨРИЙН ТОХИРГОО" in self.screen(), "Custom did not open")
        self.keys("End", "Enter")
        self.wait(lambda: (self.root / "started").exists(), "scrcpy did not start")
        pid = int((self.root / "started").read_text().strip())
        self.keys("Escape")
        self.wait(lambda: "bash-" in self.screen(), "Explicit exit did not restore shell")
        os.kill(pid, 0)
        shell_pid = int(self.tm("display-message", "-p", "-t", "qa", "#{pane_pid}").strip())
        self.assertNotEqual(os.getsid(pid), os.getsid(shell_pid))


if __name__ == "__main__":
    unittest.main()
