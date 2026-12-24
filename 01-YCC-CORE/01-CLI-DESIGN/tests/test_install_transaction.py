"""Installer failure cases: no real builds, services, compositor or user files."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1] / "scripts/install.sh"


class InstallTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        base = Path(tmp.name)
        self.repo = base / "repo"
        self.home = base / "home"
        self.bin = base / "bin"
        self.bin.mkdir()
        relative = "01-YCC-CORE/01-CLI-DESIGN/scripts/install.sh"
        self.installer = self.repo / relative
        self.installer.parent.mkdir(parents=True)
        shutil.copyfile(SOURCE, self.installer)
        self.env = dict(os.environ, HOME=str(self.home),
                        XDG_RUNTIME_DIR=str(base / "run"), XDG_CACHE_HOME=str(base / "cache"),
                        PATH=f"{self.bin}:{os.defpath}", YCC_TEST_LOG=str(base / "service.log"))
        for executable in ("make", "systemctl", "hyprctl", "meson"):
            self.mock(self.bin / executable, "exit 0")
        for relative in ("01-YCC-CORE/04-YESKO-RUNTIME/scripts/build-hyprland-ipc",
                         "04-TOUCHPAD-GESTURES/scripts/build-four-finger-ocr",
                         "01-YCC-CORE/04-YESKO-RUNTIME/bin/capture-hyprland-session"):
            self.mock(self.repo / relative, "exit 0")
        self.mock(self.repo / "04-TOUCHPAD-GESTURES/scripts/build-four-finger-ocr",
                  'case "$1" in --output) printf new-gesture > "$2"; chmod 755 "$2";; --verify-live) echo verified >> "$YCC_TEST_LOG";; *) exit 64;; esac')
        self.mock(self.repo / "10-Y-EDITOR/scripts/build-y-editor",
                  'mkdir -p "$HOME/.local/bin"; printf new-editor > "$HOME/.local/bin/y-editor"')
        for rel in (
            "01-YCC-CORE/01-CLI-DESIGN/bin/yesko",
            "01-YCC-CORE/01-CLI-DESIGN/hypr/screenshot-hotkeys.lua",
            "01-YCC-CORE/04-YESKO-RUNTIME/bin/yesko-hypr-ipc",
            "01-YCC-CORE/04-YESKO-RUNTIME/hypr/session-environment.lua",
            "01-YCC-CORE/05-SYSTEM-DOCTOR/bin/doc",
            "01-YCC-CORE/05-SYSTEM-DOCTOR/06-DNS-NETWORK-CONTROL/bin/dnsctl",
            "02-SCREEN-TO-TEXT/bin/screen-to-text", "02-SCREEN-TO-TEXT/hypr/screen-to-text.lua",
            "03-HOTKEY-TO-TEXT/bin/thk", "03-HOTKEY-TO-TEXT/bin/text-hotkey",
            "03-HOTKEY-TO-TEXT/bin/cliphist-store-filter", "03-HOTKEY-TO-TEXT/build/caps-text.so",
            "03-HOTKEY-TO-TEXT/config/runtime/snippets/file", "03-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua",
            "04-TOUCHPAD-GESTURES/bin/four-finger-ocr",
            "04-TOUCHPAD-GESTURES/systemd/yesko-four-finger-ocr.service",
            "05-BATTERY-CONTROL/bin/bat", "07-MACRO-RECORDER/bin/yesko-macro",
            "07-MACRO-RECORDER/hypr/action-macros.lua",
            "08-ANIME-ENGLISH/bin/anime-learning-file-picker",
            "09-TERMINAL-HOTKEYS/bin/yesko-auto-copy-shell",
            "09-TERMINAL-HOTKEYS/bin/phone",
            "10-Y-EDITOR/bin/swappy", "10-Y-EDITOR/bin/y-editor-control",
        ):
            self.mock(self.repo / rel, "exit 0")
        self.config = self.home / ".config/caelestia/hypr-user.lua"
        self.config.parent.mkdir(parents=True)
        self.config.write_text("-- user config\n")
        self.launcher = self.home / ".local/bin/yesko"
        self.launcher.parent.mkdir(parents=True)
        self.launcher.symlink_to("old-launcher")

    def mock(self, path, content):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text("#!/bin/sh\n" + content + "\n")
        path.chmod(0o755)

    def run_install(self):
        return subprocess.run(["bash", self.installer], env=self.env, text=True,
                              capture_output=True, timeout=10)

    def test_build_failure_never_updates_live_launcher_or_config(self):
        self.mock(self.repo / "04-TOUCHPAD-GESTURES/scripts/build-four-finger-ocr", "exit 19")
        result = self.run_install()
        self.assertEqual(result.returncode, 19, (result.stdout, result.stderr))
        self.assertEqual(os.readlink(self.launcher), "old-launcher")
        self.assertEqual(self.config.read_text(), "-- user config\n")
        self.assertFalse((self.home / ".local/bin/y-editor").exists())

    def test_reload_failure_restores_config_and_launcher_keeps_unknown_regular_files(self):
        self.mock(self.bin / "hyprctl", '[ "$1" != configerrors ] || echo rejected')
        unknown = self.home / ".local/bin/tpg"
        unknown.write_text("user-owned\n")
        retired_phone = self.home / ".local/bin/phone1"
        former_target = self.repo / "09-TERMINAL-HOTKEYS/bin/phone1"
        retired_phone.symlink_to(former_target)
        self.mock(self.bin / "systemctl", 'echo "$*" >> "$YCC_TEST_LOG"; exit 0')
        result = self.run_install()
        self.assertEqual(result.returncode, 75, (result.stdout, result.stderr))
        self.assertIn("Hyprland rejected", result.stderr)
        self.assertEqual(os.readlink(self.launcher), "old-launcher")
        self.assertEqual(self.config.read_text(), "-- user config\n")
        self.assertEqual(unknown.read_text(), "user-owned\n")
        self.assertEqual(Path(os.readlink(retired_phone)), former_target)
        self.assertFalse((self.home / ".local/bin/phone").exists())
        self.assertFalse((self.home / ".local/bin/y-editor").exists())

    def test_success_updates_launchers_but_keeps_unowned_legacy_paths(self):
        unknown = self.home / ".local/bin/tpg"
        unknown.write_text("custom tap\n")
        unrelated = self.home / ".local/bin/hk"
        unrelated.symlink_to("/unrelated/custom")
        result = self.run_install()
        self.assertEqual(result.returncode, 0, (result.stdout, result.stderr))
        self.assertIn("runtime links installed", result.stdout)
        self.assertEqual(Path(os.readlink(self.launcher)),
                         self.repo / "01-YCC-CORE/01-CLI-DESIGN/bin/yesko")
        self.assertEqual(unknown.read_text(), "custom tap\n")
        self.assertEqual(Path(os.readlink(self.home / ".local/bin/phone")),
                         self.repo / "09-TERMINAL-HOTKEYS/bin/phone")
        self.assertEqual(os.readlink(unrelated), "/unrelated/custom")
        self.assertIn("dofile", self.config.read_text())

    def test_active_gesture_service_is_restarted_and_verified(self):
        self.mock(self.bin / "systemctl", 'echo "$*" >> "$YCC_TEST_LOG"; exit 0')
        result = self.run_install()
        self.assertEqual(result.returncode, 0, (result.stdout, result.stderr))
        log = Path(self.env["YCC_TEST_LOG"]).read_text()
        self.assertIn("--user restart yesko-four-finger-ocr.service", log)
        self.assertIn("verified", log)
        self.assertEqual((self.repo / "04-TOUCHPAD-GESTURES/bin/four-finger-ocr").read_text(), "new-gesture")

    def test_live_verification_failure_restores_binary_and_restarts_previous_service(self):
        binary = self.repo / "04-TOUCHPAD-GESTURES/bin/four-finger-ocr"
        original = binary.read_bytes()
        self.mock(self.bin / "systemctl", 'echo "$*" >> "$YCC_TEST_LOG"; exit 0')
        self.mock(self.repo / "04-TOUCHPAD-GESTURES/scripts/build-four-finger-ocr",
                  'case "$1" in --output) printf new-gesture > "$2"; chmod 755 "$2";; --verify-live) exit 23;; esac')
        result = self.run_install()
        self.assertEqual(result.returncode, 23, (result.stdout, result.stderr))
        self.assertEqual(binary.read_bytes(), original)
        self.assertEqual(Path(self.env["YCC_TEST_LOG"]).read_text().count("--user restart yesko-four-finger-ocr.service"), 2)

    def test_late_session_failure_undoes_new_unit_and_restores_owned_legacy_unit(self):
        unit_dir = self.home / ".config/systemd/user"
        unit_dir.mkdir(parents=True)
        old_unit = unit_dir / "touchpad-four-finger-tap.service"
        old_target = self.repo / "04-TOUCHPAD-GESTURES/systemd/touchpad-four-finger-tap.service"
        self.mock(old_target, "exit 0")
        old_unit.symlink_to(old_target)
        self.mock(self.bin / "systemctl", '''
echo "$*" >> "$YCC_TEST_LOG"
case "$2:$4" in
  is-active:yesko-four-finger-ocr.service|is-enabled:yesko-four-finger-ocr.service) exit 1;;
esac
exit 0''')
        self.mock(self.repo / "01-YCC-CORE/04-YESKO-RUNTIME/bin/capture-hyprland-session", "exit 25")
        result = self.run_install()
        self.assertEqual(result.returncode, 25, (result.stdout, result.stderr))
        self.assertEqual(Path(os.readlink(old_unit)), old_target)
        self.assertFalse((unit_dir / "yesko-four-finger-ocr.service").is_symlink())
        self.assertEqual(self.config.read_text(), "-- user config\n")
        log = Path(self.env["YCC_TEST_LOG"]).read_text()
        self.assertIn("--user disable --now touchpad-four-finger-tap.service", log)
        self.assertIn("--user stop yesko-four-finger-ocr.service", log)
        self.assertIn("--user disable yesko-four-finger-ocr.service", log)
        self.assertIn("--user enable touchpad-four-finger-tap.service", log)
        self.assertIn("--user start touchpad-four-finger-tap.service", log)
