import contextlib
import importlib.machinery
import importlib.util
import subprocess
import time
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

loader = importlib.machinery.SourceFileLoader("insomnia_tests_backend", str(Path(__file__).resolve().parents[1] / "bin/insomniactl"))
spec = importlib.util.spec_from_loader(loader.name, loader)
backend = importlib.util.module_from_spec(spec)
loader.exec_module(backend)


class InsomniaTests(unittest.TestCase):
    def test_extension_uses_replaceable_timer_without_mutating_running_service(self):
        now = time.time()
        session = {"started_at": now-10, "ends_at": now+50, "timer_unit": "old"}
        with patch.object(backend, "_status_locked", return_value={"active": True, **session}), \
             patch.object(backend, "state_read", return_value=session), \
             patch.object(backend, "timer_start", return_value="new"), \
             patch.object(backend, "state_write") as save, \
             patch.object(backend, "cancel_timer") as cancel, patch.object(backend, "run") as run:
            backend._extend_locked(60)
        self.assertEqual(save.call_args.args[0]["ends_at"], session["ends_at"] + 60)
        self.assertEqual(save.call_args.args[0]["timer_unit"], "new")
        cancel.assert_called_once_with("old")
        run.assert_not_called()

    def test_failed_extension_keeps_previous_deadline(self):
        now = time.time()
        session = {"started_at": now-10, "ends_at": now+50, "timer_unit": "old"}
        with patch.object(backend, "_status_locked", return_value={"active": True, **session}), \
             patch.object(backend, "state_read", return_value=session), \
             patch.object(backend, "timer_start", return_value="new"), \
             patch.object(backend, "state_write", side_effect=OSError("disk full")), \
             patch.object(backend, "cancel_timer") as cancel:
            with self.assertRaises(backend.InsomniaError):
                backend._extend_locked(60)
        cancel.assert_called_once_with("new")

    def test_deadline_fallback_honours_extension(self):
        with patch.object(backend, "session_lock", side_effect=contextlib.nullcontext), \
             patch.object(backend, "state_read", return_value={"ends_at": time.time()+120}), \
             patch.object(backend.os, "kill") as kill:
            self.assertFalse(backend.enforce_session_deadline())
        kill.assert_not_called()

    def test_deadline_fallback_releases_overdue_or_missing_session(self):
        for session in ({"ends_at": time.time()-61}, None, {"ends_at": "invalid"}):
            with self.subTest(session=session), \
                 patch.object(backend, "session_lock", side_effect=contextlib.nullcontext), \
                 patch.object(backend, "state_read", return_value=session), \
                 patch.object(backend, "log_lid_action"), patch.object(backend.os, "kill") as kill:
                self.assertTrue(backend.enforce_session_deadline())
                kill.assert_called_once_with(backend.os.getpid(), backend.signal.SIGTERM)

    def test_inactive_status_never_restores_or_deletes_state(self):
        with patch.object(backend, "unit_properties", return_value={"ActiveState": "inactive"}), \
             patch.object(backend, "state_read", return_value=None), \
             patch.object(backend, "lid_state_read", return_value={"displays": [{"name": "eDP-1"}]}), \
             patch.object(backend, "finish_lid_stop") as restore, patch.object(backend, "state_clear") as clear:
            status = backend._status_locked()
        self.assertFalse(status["active"])
        self.assertTrue(status["restoration_pending"])
        restore.assert_not_called(); clear.assert_not_called()

    def test_expired_deadline_cannot_hide_active_inhibitor(self):
        with patch.object(backend, "unit_properties", return_value={"LoadState": "loaded", "ActiveState": "active"}), \
             patch.object(backend, "state_read", return_value={"ends_at": time.time()-10}), \
             patch.object(backend, "lid_state_read", return_value=None):
            status = backend._status_locked()
        self.assertTrue(status["active"])
        self.assertTrue(status["deadline_elapsed"])
        self.assertEqual(status["state"], "warning")

    def test_stale_expiry_cannot_stop_extended_session(self):
        with patch.object(backend, "session_lock", side_effect=contextlib.nullcontext), \
             patch.object(backend, "state_read", return_value={"timer_unit": "yesko-insomnia-expire-new"}), \
             patch.object(backend, "log_lid_action"), patch.object(backend, "run") as run:
            self.assertEqual(backend.expire("yesko-insomnia-expire-old"), 0)
        run.assert_not_called()

    def test_expiry_failure_preserves_session_for_retry(self):
        with patch.object(backend, "session_lock", side_effect=contextlib.nullcontext), \
             patch.object(backend, "state_read", return_value={"timer_unit": "yesko-insomnia-expire-current"}), \
             patch.object(backend, "unit_properties", return_value={"ActiveState": "active"}), \
             patch.object(backend, "log_lid_action"), \
             patch.object(backend, "run", return_value=subprocess.CompletedProcess([], 1, "stop failed")), \
             patch.object(backend, "state_clear") as clear:
            self.assertEqual(backend.expire("yesko-insomnia-expire-current"), 1)
        clear.assert_not_called()


    def test_recover_stops_known_service_without_readable_session_metadata(self):
        with tempfile.TemporaryDirectory() as directory:
            session = Path(directory) / "session.json"
            session.write_bytes(b"interrupted json")
            with patch.object(backend, "STATE_FILE", session), \
                 patch.object(backend, "unit_properties", side_effect=[
                     {"ActiveState": "inactive"}
                 ]), \
                 patch.object(backend, "command_path", return_value="mock-systemctl"), \
                 patch.object(backend, "run", return_value=subprocess.CompletedProcess([], 0, "")) as run, \
                 patch.object(backend, "cancel_timer") as cancel, \
                 patch.object(backend, "finish_lid_stop") as restore:
                result = backend._end_locked()
            run.assert_called_once_with(["mock-systemctl", "--user", "stop", backend.UNIT])
            cancel.assert_not_called()
            restore.assert_not_called()
            self.assertFalse(result["active"])
            self.assertEqual(result["state"], "warning")
            self.assertIn("preserved", result["output"])
            self.assertEqual(session.read_bytes(), b"interrupted json")

    def test_recovery_never_claims_service_stopped_if_still_deactivating(self):
        with patch.object(backend, "state_read", side_effect=backend.InsomniaError("bad state")), \
             patch.object(backend, "unit_properties", side_effect=[
                 {"ActiveState": "deactivating"}
             ]), \
             patch.object(backend, "command_path", return_value="mock-systemctl"), \
             patch.object(backend, "run", return_value=subprocess.CompletedProcess([], 1, "stop failed")) as run:
            with self.assertRaisesRegex(backend.InsomniaError, "not confirmed"):
                backend._end_locked()
        run.assert_called_once_with(["mock-systemctl", "--user", "stop", backend.UNIT])
