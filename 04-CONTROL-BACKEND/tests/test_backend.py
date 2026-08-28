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
        for module in ("hotkeys", "macros", "touchpad", "media", "downloads", "battery", "network", "updates", "tools", "health", "repository"):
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
        self.assertEqual(set(payload["modules"]), {"hotkeys", "macros", "touchpad", "media", "downloads", "battery", "network", "updates", "tools", "health", "repository"})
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

    def test_task_loading_progress_and_success(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "downloader"
            fake.write_text("#!/usr/bin/env python3\nimport pathlib, sys\noutput = pathlib.Path(sys.argv[sys.argv.index('--output') + 1])\n(output / 'result.mp4').write_text('video')\nprint('PROGRESS 50%')\nprint('PASS result.mp4')\n", encoding="utf-8")
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["downloader"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli(
                "task", "downloads", "download", "--param", "url=https://example.test/video",
                "--param", f"output={temp}", "--json-lines",
                env={"YESKO_CONTROL_MANIFEST": str(manifest_path)},
            )
            events = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(events[0]["state"], "loading")
            self.assertTrue(events[0]["task_id"])
            self.assertEqual(events[0]["owner"], "downloads")
            self.assertTrue(events[0]["cancellable"])
            self.assertEqual(events[0]["step_total"], 1)
            self.assertTrue(any(event.get("event") == "progress" for event in events))
            self.assertEqual(events[-1]["state"], "success")

    def test_downloader_status_percent_is_reliable_progress(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "downloader"
            fake.write_text(
                "#!/usr/bin/env python3\n"
                "import pathlib, sys\n"
                "output = pathlib.Path(sys.argv[sys.argv.index('--output') + 1])\n"
                "(output / 'result.mp4').write_text('video')\n"
                "print('__YESKO_PROGRESS__|downloading| 42.5%|12.4MiB|29.2MiB|3.8MiB/s|00:04')\n",
                encoding="utf-8",
            )
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["downloader"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli(
                "task", "downloads", "download", "--param", "url=https://example.test/video",
                "--param", f"output={temp}", "--json-lines",
                env={"YESKO_CONTROL_MANIFEST": str(manifest_path)},
            )
            progress = next(event for event in map(json.loads, result.stdout.splitlines()) if "progress" in event)
            self.assertEqual(progress["progress"], 42.5)
            self.assertTrue(progress["progress_reliable"])

    def test_request_id_is_retained_on_validation_error(self) -> None:
        result = self.run_cli("action", "hotkeys", "snippet_save", "--param", "key=1",
                              "--param", "text=reserved", "--request-id", "91", "--json")
        payload = json.loads(result.stdout)
        self.assertEqual(result.returncode, 2)
        self.assertEqual(payload["requestId"], 91)
        self.assertEqual(payload["state"], "error")

    def test_repository_commit_stages_source_changes_and_reports_history(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            repository = Path(temp)
            subprocess.run(["git", "init", "-q", str(repository)], check=True)
            subprocess.run(["git", "-C", str(repository), "config", "user.email", "test@example.invalid"], check=True)
            subprocess.run(["git", "-C", str(repository), "config", "user.name", "YESKO Test"], check=True)
            tracked = repository / "qml" / "Example.qml"
            tracked.parent.mkdir()
            tracked.write_text("initial\n", encoding="utf-8")
            subprocess.run(["git", "-C", str(repository), "add", "qml/Example.qml"], check=True)
            subprocess.run(["git", "-C", str(repository), "commit", "-qm", "Initial"], check=True)
            tracked.write_text("changed\n", encoding="utf-8")
            local_data = repository / "data" / "hotkey-notes.json"
            local_data.parent.mkdir()
            local_data.write_text("{\"notes\": []}\n", encoding="utf-8")
            data_readme = repository / "data" / "README.md"
            data_readme.write_text("# Local data\n", encoding="utf-8")
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["repository"]["root"] = str(repository)
            manifest_path = repository / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            status = self.run_cli("status", "repository", "--json", env={"YESKO_CONTROL_MANIFEST": str(manifest_path)})
            status_payload = json.loads(status.stdout)
            self.assertTrue(status_payload["dirty"])
            self.assertTrue(status_payload["branch"])
            self.assertEqual(status_payload["excluded_local_files"], [])
            self.assertIn("data/hotkey-notes.json", [entry["path"] for entry in status_payload["changes"]])
            self.assertIn("data/README.md", [entry["path"] for entry in status_payload["changes"]])
            commit = self.run_cli("action", "repository", "commit", "--param", "message=Update lyrics UI",
                                  "--param", "push=false", "--json", env={"YESKO_CONTROL_MANIFEST": str(manifest_path)})
            payload = json.loads(commit.stdout)
            self.assertEqual(commit.returncode, 0)
            self.assertTrue(payload["ok"])
            self.assertFalse(payload["pushed"])
            committed_files = subprocess.run(
                ["git", "-C", str(repository), "show", "--pretty=", "--name-only", "HEAD"],
                text=True,
                stdout=subprocess.PIPE,
                check=True,
            ).stdout.splitlines()
            self.assertIn("data/README.md", committed_files)
            remaining = subprocess.run(["git", "-C", str(repository), "status", "--porcelain"], text=True,
                                       stdout=subprocess.PIPE, check=True).stdout
            self.assertEqual(remaining, "")
            history = json.loads(self.run_cli("status", "repository", "--json",
                                              env={"YESKO_CONTROL_MANIFEST": str(manifest_path)}).stdout)
            self.assertEqual(history["commits"][0]["message"], "Update lyrics UI")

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

    def test_multiple_video_qualities_have_distinct_outputs(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "downloader"
            fake.write_text(
                "#!/usr/bin/env python3\n"
                "import pathlib, sys\n"
                "mode = sys.argv[sys.argv.index('--mode') + 1]\n"
                "output = pathlib.Path(sys.argv[sys.argv.index('--output') + 1])\n"
                "(output / (mode + '.mp4')).write_text(mode)\n",
                encoding="utf-8",
            )
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["downloader"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli("task", "downloads", "download", "--param", "url=https://example.test/video",
                                  "--param", "modes=video-1080,video-720", "--param", f"output={temp}", "--json-lines",
                                  env={"YESKO_CONTROL_MANIFEST": str(manifest_path)})
            events = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(result.returncode, 0)
            outputs = {item["mode"]: item["outputs"] for item in events[-1]["outputs"]}
            self.assertEqual(set(outputs), {"video-1080", "video-720"})
            self.assertNotEqual(outputs["video-1080"][0], outputs["video-720"][0])
            self.assertTrue(all(Path(path).is_file() for paths in outputs.values() for path in paths))

    def test_mixed_video_audio_extras_are_validated_per_mode(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "downloader"
            fake.write_text(
                "#!/usr/bin/env python3\n"
                "import pathlib, sys\n"
                "mode = sys.argv[sys.argv.index('--mode') + 1]\n"
                "output = pathlib.Path(sys.argv[sys.argv.index('--output') + 1])\n"
                "(output / (mode + '.out')).write_text(sys.argv[sys.argv.index('--extras') + 1])\n",
                encoding="utf-8",
            )
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["downloader"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            extras = json.dumps({"video-720": "subs,thumbnail", "audio-m4a": "cover"})
            result = self.run_cli("task", "downloads", "download", "--param", "url=https://example.test/video",
                                  "--param", "modes=video-720,audio-m4a", "--param", f"extras_by_mode={extras}",
                                  "--param", f"output={temp}", "--json-lines",
                                  env={"YESKO_CONTROL_MANIFEST": str(manifest_path)})
            events = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(result.returncode, 0)
            self.assertEqual(len(events[-1]["outputs"]), 2)
            self.assertEqual((temp_path / "yesko-video-720" / "video-720.out").read_text(), "subs,thumbnail")
            self.assertEqual((temp_path / "yesko-audio-m4a" / "audio-m4a.out").read_text(), "cover")

    def test_task_error_state_is_structured(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            fake = temp_path / "downloader"
            fake.write_text("#!/usr/bin/env python3\nprint('partial output')\nraise SystemExit(9)\n", encoding="utf-8")
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["downloader"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            result = self.run_cli("task", "downloads", "download", "--param", "url=https://example.test/fail",
                                  "--param", f"output={temp}", "--json-lines",
                                  env={"YESKO_CONTROL_MANIFEST": str(manifest_path)})
            events = [json.loads(line) for line in result.stdout.splitlines()]
            self.assertEqual(result.returncode, 1)
            self.assertEqual(events[-1]["state"], "error")
            self.assertEqual(events[-1]["exit_code"], 9)

    def test_task_cancel_terminates_transient_process_group(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            temp_path = Path(temp)
            child_pid = temp_path / "child.pid"
            fake = temp_path / "downloader"
            fake.write_text(
                "#!/usr/bin/env python3\n"
                "import os, time\n"
                f"open({str(child_pid)!r}, 'w').write(str(os.getpid()))\n"
                "print('runner ready', flush=True)\n"
                "time.sleep(30)\n",
                encoding="utf-8",
            )
            fake.chmod(0o755)
            manifest = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            manifest["commands"]["downloader"] = str(fake)
            manifest_path = temp_path / "manifest.json"
            manifest_path.write_text(json.dumps(manifest), encoding="utf-8")
            env = os.environ.copy()
            env.update({"YESKO_CONTROL_ROOT": str(ROOT), "YESKO_CONTROL_MANIFEST": str(manifest_path)})
            process = subprocess.Popen(
                [str(CLI), "task", "downloads", "download", "--param", "url=https://example.test/slow",
                 "--param", f"output={temp}", "--json-lines"],
                text=True, stdout=subprocess.PIPE, stderr=subprocess.PIPE, env=env,
            )
            assert process.stdout is not None
            first = process.stdout.readline()
            second = process.stdout.readline()
            self.assertIn('"state":"loading"', first)
            self.assertIn("runner ready", second)
            pid = int(child_pid.read_text(encoding="utf-8"))
            process.terminate()
            stdout, stderr = process.communicate(timeout=8)
            events = [json.loads(line) for line in (first + second + stdout).splitlines()]
            self.assertEqual(events[-1]["state"], "cancelled")
            with self.assertRaises(ProcessLookupError):
                os.kill(pid, 0)

    def test_invalid_task_returns_error_without_shell_execution(self) -> None:
        result = self.run_cli("task", "downloads", "download", "--param", "url=$(touch /tmp/should-not-exist)", "--json-lines")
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
            ("battery", "full_timer", "0"),
            ("battery", "full_timer", "--help"),
            ("network", "dns_on", "extra"),
        ):
            with self.subTest(arguments=arguments):
                result = subprocess.run([str(broker), *arguments], input="ignored\n", text=True,
                                        stdout=subprocess.PIPE, stderr=subprocess.PIPE, check=False)
                self.assertEqual(result.returncode, 64)
                self.assertIn("not allowlisted", result.stderr)

    def test_timeout_and_log_redaction(self) -> None:
        result = run_command([sys.executable, "-c", "import time; time.sleep(1)"], timeout=0.05)
        self.assertEqual(result.returncode, 124)
        secret = "never-log-this-418"
        self.assertEqual(redact(f"password={secret}", [secret]), "password=****")

    def test_native_broker_contains_only_fixed_command_routes(self) -> None:
        source = (ROOT / "src" / "native" / "yesko-auth-broker.c").read_text(encoding="utf-8")
        self.assertIn('strcmp(argv[1], "battery")', source)
        self.assertIn('strcmp(argv[1], "network")', source)
        self.assertIn('strcmp(argv[1], "updates")', source)
        self.assertNotIn("/bin/sh", source)
        self.assertNotIn("system(", source)

    def test_manifest_validation_and_relative_command_resolution(self) -> None:
        with patch.dict(os.environ, {"YESKO_CONTROL_ROOT": str(ROOT)}, clear=False):
            manifest = load_manifest()
            self.assertEqual(manifest["schema"], 1)
            expected = (ROOT / manifest["commands"]["hotkeys"]).resolve()
            self.assertEqual(Path(command_path("hotkeys")), expected)
        with tempfile.TemporaryDirectory() as temp:
            broken = json.loads((ROOT / "manifest.json").read_text(encoding="utf-8"))
            del broken["commands"]["downloader"]
            path = Path(temp) / "manifest.json"
            path.write_text(json.dumps(broken), encoding="utf-8")
            with patch.dict(os.environ, {"YESKO_CONTROL_MANIFEST": str(path)}, clear=False):
                with self.assertRaises(ControlError):
                    load_manifest()


if __name__ == "__main__":
    unittest.main()
