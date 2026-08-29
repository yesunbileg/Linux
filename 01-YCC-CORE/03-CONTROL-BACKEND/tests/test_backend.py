from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "bin" / "yesko-control"
sys.path.insert(0, str(ROOT / "src"))

from yesko_control.core import _hotkey_mutation, redact, run_command
from yesko_control.config import command_path, load_manifest
from yesko_control.errors import ControlError
from unittest.mock import patch


class BackendContractTests(unittest.TestCase):
    def test_hotkey_backend_dynamic_import_supports_dataclasses(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            module = Path(temp) / "hotkey.py"
            module.write_text(
                "import dataclasses\n"
                "@dataclasses.dataclass\n"
                "class Entry:\n"
                "    hotkey_id: str\n"
                "    key: str\n"
                "    text: str\n"
                "class Backend:\n"
                "    def save(self, old_id, key, text):\n"
                "        return Entry('alt-' + key.lower(), key, text)\n",
                encoding="utf-8",
            )
            with patch("yesko_control.core._command", return_value=str(module)):
                result = _hotkey_mutation("snippet_save", {"key": "P", "text": "test"})
            self.assertTrue(result["ok"])
            self.assertEqual(result["detail"]["id"], "alt-p")

    @classmethod
    def setUpClass(cls) -> None:
        super().setUpClass()
        cls._broker_temp = None
        compiler = shutil.which("cc")
        if compiler is None:
            cls.broker_binary = None
            return
        cls._broker_temp = tempfile.TemporaryDirectory(prefix="yesko-broker-test-")
        output = Path(cls._broker_temp.name) / "yesko-auth-broker"
        source = ROOT / "src" / "native" / "yesko-auth-broker.c"
        result = subprocess.run(
            [
                compiler,
                "-std=c11",
                "-D_POSIX_C_SOURCE=200809L",
                '-DYESKO_BATTERY_TOOL="/usr/bin/true"',
                '-DYESKO_DNS_TOOL="/usr/bin/true"',
                "-Wall",
                "-Wextra",
                "-Werror",
                str(source),
                "-o",
                str(output),
            ],
            text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False,
        )
        if result.returncode != 0:
            raise RuntimeError(f"Could not compile test broker: {result.stderr}")
        cls.broker_binary = output

    @classmethod
    def tearDownClass(cls) -> None:
        if cls._broker_temp is not None:
            cls._broker_temp.cleanup()
        super().tearDownClass()

    def require_broker(self) -> Path:
        if self.broker_binary is None:
            self.skipTest("C compiler and prebuilt authentication broker are both unavailable")
        return self.broker_binary
    def run_cli(self, *args: str, env: dict[str, str] | None = None, input_text: str | None = None) -> subprocess.CompletedProcess[str]:
        merged = os.environ.copy()
        merged["YESKO_CONTROL_ROOT"] = str(ROOT)
        if env:
            merged.update(env)
        return subprocess.run([str(CLI), *args], input=input_text, text=True, stdout=subprocess.PIPE,
                              stderr=subprocess.PIPE, env=merged, check=False, timeout=30)

    def test_every_status_has_json_contract(self) -> None:
        for module in ("hotkeys", "macros", "touchpad", "battery", "network", "updates", "tools", "health"):
            with self.subTest(module=module):
                result = self.run_cli("status", module, "--json")
                payload = json.loads(result.stdout)
                self.assertEqual(payload["module"], module)
                self.assertIn("state", payload)
                self.assertIn("ok", payload)

    def test_snapshot_is_one_shot_json(self) -> None:
        result = self.run_cli("snapshot", "--json")
        payload = json.loads(result.stdout)
        self.assertEqual(payload["contract"], 1)
        self.assertEqual(set(payload["modules"]), {"hotkeys", "macros", "touchpad", "battery", "network", "updates", "tools", "health"})
        self.assertIsNone(payload["overview"]["running_task"])

    def test_macro_status_exposes_six_fixed_slots(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            result = self.run_cli(
                "status", "macros", "--json",
                env={
                    "YESKO_MACRO_STATE": str(Path(temp) / "slots.json"),
                    "YESKO_MACRO_RUNTIME": str(Path(temp) / "runtime"),
                    "YESKO_MACRO_NO_NOTIFY": "1",
                },
            )
            payload = json.loads(result.stdout)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual([item["slot"] for item in payload["slots"]], [5, 6, 7, 8, 9, 0])
            self.assertTrue(all(item["saved"] is False for item in payload["slots"]))
            self.assertEqual(payload["storage"]["version"], 2)
            self.assertEqual(payload["storage"]["event_format"], "delta-json-gzip-v1")
            self.assertEqual(payload["storage"]["compressed_bytes"], 0)
            self.assertEqual(payload["humanSummary"], "0 of 6 action macros saved.")

    def test_macro_record_task_uses_allowlisted_helper(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "yesko-macro"
            fake.write_text(
                "#!/bin/sh\n"
                "[ \"$1\" = record ] || exit 8\n"
                "printf '%s\\n' 'Armed · press Alt+F9 to start recording'\n"
                "printf '%s\\n' 'Saved · Alt+5 · 4 events · 1.00s'\n",
                encoding="utf-8",
            )
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["macro_recorder"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli(
                "task", "macros", "record", "--param", "slot=5",
                "--param", "name=Open Codex", "--json-lines",
                env={"YESKO_CONTROL_MANIFEST": str(manifest_path)},
            )
            events = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(events[0]["module"], "macros")
            self.assertEqual(events[0]["stage"] if "stage" in events[0] else events[0]["action"], "record")
            self.assertTrue(any("Alt+F9" in event.get("message", "") for event in events))
            self.assertEqual(events[-1]["state"], "success")

    def test_request_id_is_retained_on_validation_error(self) -> None:
        result = self.run_cli("action", "hotkeys", "snippet_save", "--param", "key=1",
                              "--param", "text=reserved", "--request-id", "91", "--json")
        payload = json.loads(result.stdout)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(payload["requestId"], 91)
        self.assertEqual(payload["state"], "error")

    def test_screen_to_text_action_starts_configured_capture(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            marker = temp_path / "started"
            fake = temp_path / "screen-to-text"
            fake.write_text("#!/bin/sh\nprintf started > \"$SCREEN_TO_TEXT_MARKER\"\n", encoding="utf-8")
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["screen_to_text"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli("action", "tools", "screen_to_text", "--json",
                                  env={"YESKO_CONTROL_MANIFEST": str(manifest_path),
                                       "SCREEN_TO_TEXT_MARKER": str(marker)})
            payload = json.loads(result.stdout)
            self.assertEqual(result.returncode, 0)
            self.assertTrue(payload["ok"])
            self.assertEqual(payload["humanSummary"], "Screen to Text capture started.")
            for _ in range(20):
                if marker.exists():
                    break
                time.sleep(0.01)
            self.assertTrue(marker.exists())

    def test_screen_to_text_rejects_invalid_language_selection(self) -> None:
        result = self.run_cli("action", "tools", "screen_to_text", "--param", "languages=eng;rm", "--json")
        payload = json.loads(result.stdout)
        self.assertEqual(result.returncode, 2)
        self.assertFalse(payload["ok"])
        self.assertIn("invalid OCR language selection", payload["error"])

    def test_screen_to_text_saved_area_round_trip_and_backup(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            area_file = Path(temp) / "capture-area.json"
            environment = {"SCREEN_TO_TEXT_AREA_FILE": str(area_file)}
            saved = self.run_cli(
                "action", "tools", "screen_to_text_area_save",
                "--param", "x=-12", "--param", "y=34",
                "--param", "width=640", "--param", "height=240", "--json",
                env=environment,
            )
            payload = json.loads(saved.stdout)
            self.assertEqual(saved.returncode, 0, saved.stderr)
            self.assertTrue(payload["ok"])
            self.assertEqual(payload["humanSummary"], "Saved OCR area updated.")
            self.assertEqual(payload["screen_to_text_area"]["x"], -12)
            self.assertEqual(payload["screen_to_text_area"]["width"], 640)
            self.assertTrue((Path(temp) / "capture-area.backup.json").is_file())

            status = json.loads(self.run_cli("status", "tools", "--json", env=environment).stdout)
            self.assertTrue(status["screen_to_text_area"]["configured"])
            self.assertEqual(status["screen_to_text_area"]["y"], 34)
            self.assertEqual(status["screen_to_text_area"]["height"], 240)

            rejected = self.run_cli(
                "action", "tools", "screen_to_text_area_save",
                "--param", "x=0", "--param", "y=0",
                "--param", "width=0", "--param", "height=240", "--json",
                env=environment,
            )
            rejected_payload = json.loads(rejected.stdout)
            self.assertNotEqual(rejected.returncode, 0)
            self.assertFalse(rejected_payload["ok"])
            self.assertEqual(json.loads(area_file.read_text(encoding="utf-8"))["width"], 640)

    def test_screen_to_text_area_selector_uses_configured_backend(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "screen-to-text"
            fake.write_text(
                "#!/bin/sh\n"
                "[ \"$1\" = \"--area-select-save\" ] || exit 9\n"
                "printf '%s\\n' '{\"version\":1,\"configured\":true,\"x\":20,\"y\":30,\"width\":500,\"height\":180,\"updated_at\":null}'\n",
                encoding="utf-8",
            )
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["screen_to_text"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli(
                "action", "tools", "screen_to_text_area_select", "--json",
                env={"YESKO_CONTROL_MANIFEST": str(manifest_path)},
            )
            payload = json.loads(result.stdout)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertTrue(payload["ok"])
            self.assertEqual(payload["humanSummary"], "Screen area selected and saved.")
            self.assertEqual(payload["screen_to_text_area"]["width"], 500)

    def test_invalid_task_returns_error_without_shell_execution(self) -> None:
        result = self.run_cli("task", "unknown", "$(touch /tmp/should-not-exist)", "--json-lines")
        payload = json.loads(result.stdout)
        self.assertEqual(result.returncode, 2)
        self.assertFalse(payload["ok"])
        self.assertFalse(Path("/tmp/should-not-exist").exists())

    def test_password_is_only_forwarded_on_stdin(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            record = temp_path / "record.json"
            broker = temp_path / "broker"
            broker.write_text(
                "#!/usr/bin/env python3\n"
                "import json, os, sys\n"
                "secret=sys.stdin.readline().rstrip('\\n')\n"
                "leaked=secret in (' '.join(sys.argv) + '\\n' + '\\n'.join(f'{k}={v}' for k,v in os.environ.items()))\n"
                "open(os.environ['BROKER_RECORD'],'w').write(json.dumps({'argv':sys.argv[1:],'leaked':leaked}))\n"
                "print('authorized')\n",
                encoding="utf-8",
            )
            broker.chmod(0o755)
            secret = "unit-test-password-7391"
            result = self.run_cli(
                "action", "network", "dns_on", "--auth-stdin", "--json",
                env={"YESKO_AUTH_BROKER": str(broker), "BROKER_RECORD": str(record)}, input_text=secret + "\n",
            )
            payload = json.loads(result.stdout)
            audit = json.loads(record.read_text(encoding="utf-8"))
            self.assertTrue(payload["ok"])
            self.assertEqual(audit["argv"], ["network", "dns_on"])
            self.assertFalse(audit["leaked"])
            self.assertNotIn(secret, result.stdout + result.stderr)

    def test_privileged_action_rejects_missing_auth_channel(self) -> None:
        result = self.run_cli("action", "battery", "safe", "--json")
        self.assertEqual(result.returncode, 2)
        self.assertIn("requires --auth-stdin", result.stdout)

    def test_broker_rejects_arbitrary_commands_before_reading_password(self) -> None:
        broker = self.require_broker()
        result = subprocess.run([str(broker), "shell", "anything"], input="ignored\n", text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        self.assertEqual(result.returncode, 64)
        self.assertIn("not allowlisted", result.stderr)

    def test_broker_empty_password_is_cancelled_without_sudo(self) -> None:
        broker = self.require_broker()
        result = subprocess.run([str(broker), "updates", "authorize"], input="", text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
        self.assertEqual(result.returncode, 65)
        self.assertIn("empty or too long", result.stderr)

    def test_broker_rejects_unexpected_or_invalid_optional_values(self) -> None:
        broker = self.require_broker()
        for arguments in (
            ("battery", "safe", "extra"),
            ("battery", "full_timer"),
            ("battery", "full_timer_cancel"),
            ("battery", "full_timer", "0"),
            ("battery", "full_timer", "--help"),
            ("network", "dns_on", "extra"),
        ):
            with self.subTest(arguments=arguments):
                result = subprocess.run([str(broker), *arguments], input="ignored\n", text=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
                self.assertEqual(result.returncode, 64)
                expected = "expected module and action" if len(arguments) != 2 else "not allowlisted"
                self.assertIn(expected, result.stderr)

    def test_timeout_and_log_redaction(self) -> None:
        result = run_command([sys.executable, "-c", "import time; time.sleep(1)"], timeout=0.05)
        self.assertEqual(result.returncode, 124)
        secret = "never-log-this-418"
        self.assertEqual(redact(f"password={secret}", [secret]), "password=****")

    def test_native_broker_contains_only_fixed_command_routes(self) -> None:
        source = (ROOT / "src" / "native" / "yesko-auth-broker.c").read_text(encoding="utf-8")
        core_source = (ROOT / "src" / "yesko_control" / "core.py").read_text(encoding="utf-8")
        self.assertIn('strcmp(argv[1], "battery")', source)
        self.assertIn('strcmp(argv[1], "network")', source)
        self.assertIn('strcmp(argv[1], "updates")', source)
        self.assertNotIn("/bin/sh", source)
        self.assertNotIn("system(", source)
        for removed_action in (
            "install_timer", "full_timer", "full_timer_cancel",
            "dns_rollback", "dns_fallback_on", "dns_fallback_off",
        ):
            self.assertNotIn(removed_action, source)
            self.assertNotIn(removed_action, core_source)

    def test_manifest_validation_and_relative_command_resolution(self) -> None:
        with patch.dict(os.environ, {"YESKO_CONTROL_ROOT": str(ROOT)}, clear=False):
            manifest = load_manifest()
            self.assertEqual(manifest["schema"], 1)
            expected = (ROOT / manifest["commands"]["hotkeys"]).resolve()
            self.assertEqual(Path(command_path("hotkeys")), expected)
        with tempfile.TemporaryDirectory() as temp:
            broken = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            del broken["commands"]["hotkeys"]
            path = Path(temp) / "manifest.json"
            path.write_text(json.dumps(broken), encoding="utf-8")
            with patch.dict(os.environ, {"YESKO_CONTROL_MANIFEST": str(path)}, clear=False):
                with self.assertRaises(ControlError):
                    load_manifest()


if __name__ == "__main__":
    unittest.main()
