"""Custom must use the chosen transport and device, and defer changes to Run."""

import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


sys.dont_write_bytecode = True
SPEC = importlib.util.spec_from_file_location(
    "phone_custom", Path(__file__).resolve().parents[1] / "lib/phone-custom.py",
)
phone = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = phone
SPEC.loader.exec_module(phone)


def result(stdout="", returncode=0, stderr=""):
    return subprocess.CompletedProcess([], returncode, stdout, stderr)


class CustomTests(unittest.TestCase):
    def setUp(self):
        directory = self.enterContext(tempfile.TemporaryDirectory())
        self.enterContext(mock.patch.dict("os.environ", {
            "XDG_STATE_HOME": directory, "XDG_CACHE_HOME": directory,
        }))

    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_uses_selected_phone_and_verifies_hotspot_endpoint(self, run):
        self.assertTrue(callable(getattr(phone, "setup_wifi_via_usb", None)), "USB-to-Wi-Fi setup is missing")
        run.side_effect = [result("device\n"), result("hardware-two\n"),
                           result("4: rmnet0 inet 10.1.2.3/24 scope global rmnet0\n"
                                  "18: swlan0 inet 192.168.88.196/24 scope global swlan0\n"
                                  "31: tun1 inet 10.111.222.1/24 scope global tun1\n"),
                           result("restarting in TCP mode port: 5555"), result("connected"),
                           result("device\n"), result("hardware-two\n")]
        devices = [phone.Device("usb-one", "One", "USB"), phone.Device("usb-two", "Two", "USB")]
        stages = []
        device = phone.setup_wifi_via_usb("usb-two", devices, stages.append)
        self.assertEqual(device, phone.Device("192.168.88.196:5555", "Two", "Wi-Fi"))
        self.assertEqual([call.args[0] for call in run.call_args_list], [
            ["adb", "-s", "usb-two", "get-state"],
            ["adb", "-s", "usb-two", "shell", "getprop", "ro.serialno"],
            ["adb", "-s", "usb-two", "shell", "ip", "-o", "-4", "addr", "show"],
            ["adb", "-s", "usb-two", "tcpip", "5555"],
            ["adb", "connect", "192.168.88.196:5555"],
            ["adb", "-s", "192.168.88.196:5555", "get-state"],
            ["adb", "-s", "192.168.88.196:5555", "shell", "getprop", "ro.serialno"],
        ])
        self.assertGreaterEqual(len(stages), 3)
        self.assertEqual(phone.saved_wifi(), {
            "endpoint": "192.168.88.196:5555", "model": "Two", "identity": "hardware-two",
        })

    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_rejects_unknown_or_non_usb_target_before_commands(self, run):
        self.assertTrue(callable(getattr(phone, "setup_wifi_via_usb", None)), "USB-to-Wi-Fi setup is missing")
        for devices in ([], [phone.Device("usb-one", "One", "Wi-Fi")]):
            with self.subTest(devices=devices), self.assertRaises(ValueError):
                phone.setup_wifi_via_usb("usb-one", devices)
        run.assert_not_called()

    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_rejects_missing_ambiguous_or_cellular_addresses_before_tcpip(self, run):
        self.assertTrue(callable(getattr(phone, "setup_wifi_via_usb", None)), "USB-to-Wi-Fi setup is missing")
        for addresses in ("4: rmnet0 inet 10.1.2.3/24\n31: tun1 inet 10.111.222.1/24",
                          "18: wlan0 inet 192.168.1.20/24\n19: swlan0 inet 192.168.88.196/24",
                          "18: wlan0 inet 999.1.2.3/24"):
            run.reset_mock()
            run.side_effect = [result("device"), result("hardware-one"), result(addresses)]
            with self.subTest(addresses=addresses), self.assertRaises(ValueError):
                phone.setup_wifi_via_usb("usb-one", [phone.Device("usb-one", "One", "USB")])
            self.assertFalse(any("tcpip" in call.args[0] for call in run.call_args_list))

    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_stops_when_tcpip_enable_fails(self, run):
        self.assertTrue(callable(getattr(phone, "setup_wifi_via_usb", None)), "USB-to-Wi-Fi setup is missing")
        run.side_effect = [result("device"), result("hardware-one"),
                           result("18: wlan0 inet 192.168.1.20/24"), result("", 1, "permission denied")]
        with self.assertRaisesRegex(ValueError, "permission denied"):
            phone.setup_wifi_via_usb("usb-one", [phone.Device("usb-one", "One", "USB")])
        self.assertFalse(any(call.args[0][1:2] == ["connect"] for call in run.call_args_list))

    @mock.patch.object(phone.time, "sleep")
    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_retries_adb_restart_but_rejects_wrong_remote_phone(self, run, _sleep):
        self.assertTrue(callable(getattr(phone, "setup_wifi_via_usb", None)), "USB-to-Wi-Fi setup is missing")
        run.side_effect = [result("device"), result("hardware-one"),
                           result("18: wlan0 inet 192.168.1.20/24"), result("restarting"),
                           result("failed to connect"), result("", 1),
                           result("connected"), result("device"), result("different-hardware")]
        with self.assertRaisesRegex(ValueError, "өөр утас"):
            phone.setup_wifi_via_usb("usb-one", [phone.Device("usb-one", "One", "USB")])
        self.assertEqual(sum(call.args[0][1:2] == ["connect"] for call in run.call_args_list), 2)

    @mock.patch.object(phone.time, "sleep")
    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_unready_endpoint_has_bounded_retries_and_reports_partial_state(self, run, _sleep):
        self.assertTrue(callable(getattr(phone, "setup_wifi_via_usb", None)), "USB-to-Wi-Fi setup is missing")
        replies = iter([result("device"), result("hardware-one"), result("18: wlan0 inet 192.168.1.20/24"), result("restarting")])
        def respond(command, **kwargs):
            if command[1:2] == ["connect"]:
                return result("failed to connect")
            if command == ["adb", "-s", "192.168.1.20:5555", "get-state"]:
                return result("", 1)
            return next(replies)
        run.side_effect = respond
        with self.assertRaisesRegex(ValueError, "идэвхжсэн"):
            phone.setup_wifi_via_usb("usb-one", [phone.Device("usb-one", "One", "USB")])
        attempts = sum(call.args[0][1:2] == ["connect"] for call in run.call_args_list)
        self.assertGreaterEqual(attempts, 2)
        self.assertLessEqual(attempts, 6)

    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_missing_usb_identity_never_enables_tcpip(self, run):
        run.side_effect = [result("device"), result("")]
        with self.assertRaisesRegex(ValueError, "таних дугаар"):
            phone.setup_wifi_via_usb("usb-one", [phone.Device("usb-one", "One", "USB")])
        self.assertFalse(any("tcpip" in call.args[0] for call in run.call_args_list))

    @mock.patch.object(phone.subprocess, "run")
    def test_usb_wifi_identity_timeout_reports_already_enabled_tcpip(self, run):
        run.side_effect = [result("device"), result("hardware-one"),
                           result("18: wlan0 inet 192.168.1.20/24"), result("restarting"),
                           result("connected"), result("device"), subprocess.TimeoutExpired(["adb"], 5)]
        with self.assertRaisesRegex(ValueError, "идэвхжсэн"):
            phone.setup_wifi_via_usb("usb-one", [phone.Device("usb-one", "One", "USB")])

    def test_connect_only_navigation_skips_inactive_settings_both_directions(self):
        rows = [(key, "", "") for key in ("connection", "device", "display", "control", "audio", "quality", "run")]
        self.assertEqual(phone.move_selection(rows, 2, 1, False), 6)
        self.assertEqual(phone.move_selection(rows, 6, -1, False), 2)
        self.assertEqual(phone.move_selection(rows, 2, 1, True), 3)

    @mock.patch.object(phone.subprocess, "run")
    def test_discovery_only_lists_authorized_physical_devices(self, run):
        run.return_value = result("""List of devices attached
usb-one device usb:1-2 model:Samsung_S10 transport_id:1
usb-two unauthorized usb:1-3 model:Other
192.168.1.20:5555 device model:Wireless_Phone
adb-serial._adb-tls-connect._tcp device model:Android
emulator-5554 device model:Emulator
offline-one offline usb:1-4
""")
        devices, error = phone.discover()
        self.assertEqual(error, "")
        self.assertEqual([(d.serial, d.connection) for d in devices], [
            ("usb-one", "USB"), ("192.168.1.20:5555", "Wi-Fi"),
            ("adb-serial._adb-tls-connect._tcp", "Wi-Fi"),
        ])
        self.assertEqual(devices[0].model, "Samsung S10")
        self.assertEqual(run.call_args.args[0], ["adb", "devices", "-l"])
        self.assertEqual(run.call_count, 1)

    def test_endpoints_default_port_and_reject_invalid_values(self):
        self.assertEqual(phone.normalize_endpoint("192.168.1.20"), "192.168.1.20:5555")
        self.assertEqual(phone.normalize_endpoint("[::1]:40111"), "[::1]:40111")
        for value in ("", "--help", "host:0", "host:65536", "host:abc", "host;touch /tmp/x", "$(id)"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                phone.normalize_endpoint(value)

    @mock.patch.object(phone.shutil, "which", return_value="/installed")
    @mock.patch.object(phone.subprocess, "run")
    def test_prepare_does_not_connect_and_does_not_substitute_another_phone(self, run, _which):
        devices = [phone.Device("usb-one", "Phone", "USB")]
        with self.assertRaises(ValueError):
            phone.prepare_target(phone.Settings(), devices)
        with self.assertRaises(ValueError):
            phone.prepare_target(phone.Settings(serial="usb-two"), devices)
        with self.assertRaises(ValueError):
            phone.prepare_target(phone.Settings(connection="Wi-Fi", serial="usb-one"), devices)
        self.assertEqual(phone.prepare_target(phone.Settings(serial="usb-one"), devices), "usb-one")
        self.assertEqual(phone.prepare_target(phone.Settings(connection="Wi-Fi", endpoint="host"), []), "host:5555")
        run.assert_not_called()

    def test_reads_existing_wireless_endpoint_and_persists_confirmed_phone(self):
        with tempfile.TemporaryDirectory() as temp, mock.patch.dict("os.environ", {
            "XDG_STATE_HOME": temp, "XDG_CACHE_HOME": temp,
        }):
            legacy = Path(temp) / "phone-use" / "last-wireless-endpoint"
            legacy.parent.mkdir()
            legacy.write_text("old-phone:48123\n")
            self.assertEqual(phone.saved_wifi()["endpoint"], "old-phone:48123")
            phone.remember_wifi("my-phone:5555", "My Phone", "usb-one")
            self.assertEqual(phone.saved_wifi(), {
                "endpoint": "my-phone:5555", "model": "My Phone", "identity": "usb-one",
            })
            self.assertEqual(phone.wifi_state_file().stat().st_mode & 0o777, 0o600)

    def test_history_keeps_previous_devices_and_updates_a_known_phone_address(self):
        phone.remember_wifi("tablet:40111", "Tablet", "hardware-tablet")
        phone.remember_wifi("phone:41440", "Phone", "hardware-phone")
        phone.remember_wifi("tablet:52742", "Tablet", "hardware-tablet")
        self.assertEqual([row["endpoint"] for row in phone.saved_devices()],
                         ["tablet:52742", "phone:41440"])
        self.assertEqual(phone.saved_wifi(), phone.saved_devices()[0])

    def test_history_imports_singular_record_and_both_legacy_caches(self):
        state = phone.wifi_state_file()
        state.parent.mkdir()
        state.write_text('{"endpoint":"old-current:43214","model":"Phone","identity":"hardware"}')
        cache = state.parent.parent / "phone-use"
        cache.mkdir()
        (cache / "last-wireless-endpoint").write_text("paired-phone:39111")
        (cache / "last-ip").write_text("usb-phone")
        self.assertEqual([row["endpoint"] for row in phone.saved_devices()],
                         ["old-current:43214", "paired-phone:39111", "usb-phone:5555"])

    def test_forget_removes_one_legacy_entry_permanently(self):
        cache = phone.wifi_state_file().parent.parent / "phone-use"
        cache.mkdir()
        (cache / "last-wireless-endpoint").write_text("old-pair:39111")
        (cache / "last-ip").write_text("other-phone")
        phone.forget_wifi("old-pair:39111", "")
        self.assertEqual([d["endpoint"] for d in phone.saved_devices()], ["other-phone:5555"])
        phone.forget_wifi("other-phone:5555", "")
        self.assertEqual(phone.saved_devices(), [])
        self.assertTrue((cache / "last-ip").exists())

    def test_forget_rejects_a_changed_saved_entry(self):
        phone.remember_wifi("phone:5555", "Actual Phone", "current")
        with self.assertRaises(ValueError):
            phone.forget_wifi("phone:5555", "old")
        self.assertEqual(phone.saved_wifi()["identity"], "current")

    @mock.patch.object(phone.subprocess, "run")
    def test_reused_address_for_an_older_phone_rejects_the_wrong_identity(self, run):
        phone.remember_wifi("host:5555", "My Phone", "my-phone")
        phone.remember_wifi("newer:5555", "Newer Phone", "newer-phone")
        run.side_effect = [result("connected"), result("device"), result("different-phone")]
        with self.assertRaisesRegex(ValueError, "өөр утас"):
            phone.launch(phone.Settings(connection="Wi-Fi", endpoint="host:5555"), "host:5555")
        self.assertEqual(run.call_count, 3)
        self.assertEqual(phone.saved_wifi()["endpoint"], "newer:5555")

    @mock.patch.object(phone.subprocess, "run")
    def test_stale_selected_row_never_mirrors_new_owner_of_its_address(self, run):
        phone.remember_wifi("old:5555", "Phone A", "a")
        phone.remember_wifi("moved:5555", "Phone A", "a")
        phone.remember_wifi("old:5555", "Phone B", "b")
        run.side_effect = [result("connected"), result("device"), result("b")]
        with self.assertRaisesRegex(ValueError, "өөр утас"):
            phone.launch(phone.Settings(connection="Wi-Fi", endpoint="old:5555"),
                         "old:5555", expected_identity="a")
        self.assertEqual(run.call_count, 3)

    @mock.patch.object(phone.subprocess, "run")
    def test_connect_only_never_starts_scrcpy(self, run):
        run.side_effect = [result("connected"), result("device\n"),
                           result("hardware-one"), result("My Phone")]
        settings = phone.Settings(connection="Wi-Fi", endpoint="host:5555", display=False)
        self.assertEqual(phone.launch(settings, "host:5555"), 0)
        self.assertEqual([call.args[0] for call in run.call_args_list], [
            ["adb", "connect", "host:5555"], ["adb", "-s", "host:5555", "get-state"],
            ["adb", "-s", "host:5555", "shell", "getprop", "ro.serialno"],
            ["adb", "-s", "host:5555", "shell", "getprop", "ro.product.model"],
        ])
        self.assertEqual(phone.saved_wifi(), {
            "endpoint": "host:5555", "model": "My Phone", "identity": "hardware-one",
        })

    @mock.patch.object(phone.subprocess, "run")
    def test_ready_wireless_device_is_not_reconnected(self, run):
        run.return_value = result("device\n")
        settings = phone.Settings(connection="Wi-Fi", serial="adb-known", display=False)
        self.assertEqual(phone.launch(settings, "adb-known"), 0)
        self.assertEqual(run.call_args.args[0], ["adb", "-s", "adb-known", "get-state"])
        self.assertEqual(run.call_count, 1)

    @mock.patch.object(phone.subprocess, "run")
    def test_paired_mdns_device_records_current_connect_port(self, run):
        serial = "adb-known._adb-tls-connect._tcp"
        run.side_effect = [
            result("device"),
            result("adb-other _adb-tls-connect._tcp. 192.168.1.8:45678\n"
                   "adb-known _adb-tls-connect._tcp. 192.168.1.9:54321\n"),
            result("usb-one"),
        ]
        self.assertEqual(phone.launch(phone.Settings(connection="Wi-Fi", serial=serial, display=False),
                                      serial, "Paired Phone"), 0)
        self.assertEqual(phone.saved_wifi(), {
            "endpoint": "192.168.1.9:54321", "model": "Paired Phone", "identity": "usb-one",
        })

    @mock.patch.object(phone.subprocess, "run")
    def test_pairing_does_not_connect_a_different_host(self, run):
        with self.assertRaisesRegex(ValueError, "нэг IP"):
            phone.pair_wifi("phone-one:38123", "phone-two:40111", "123456")
        run.assert_not_called()

    @mock.patch.object(phone, "adb_command")
    def test_ambiguous_mdns_address_does_not_replace_saved_phone(self, adb):
        phone.remember_wifi("known-device:40111", "Known Phone", "known")
        adb.return_value = result("adb-current _adb-tls-connect._tcp. 192.168.1.8:41444\n"
                                  "adb-current _adb-tls-connect._tcp. 192.168.1.9:54321\n")
        self.assertIsNone(phone.remember_target("adb-current._adb-tls-connect._tcp", "Current Phone"))
        self.assertEqual(phone.saved_wifi()["endpoint"], "known-device:40111")

    @mock.patch.object(phone.subprocess, "run")
    def test_unready_phone_never_opens_mirror(self, run):
        run.return_value = result("offline", 1)
        with self.assertRaises(ValueError):
            phone.launch(phone.Settings(serial="usb-one"), "usb-one")
        self.assertEqual(run.call_count, 1)

    @mock.patch.object(phone.subprocess, "run")
    def test_failed_connect_does_not_report_success(self, run):
        run.return_value = result("", 1, "connection refused")
        with self.assertRaisesRegex(ValueError, "connection refused"):
            phone.launch(phone.Settings(connection="Wi-Fi"), "host:5555")
        self.assertEqual(run.call_count, 1)

    @mock.patch.object(phone.subprocess, "run")
    def test_adb_connect_exit_zero_but_unready_is_rejected(self, run):
        run.side_effect = [result("failed to connect"), result("", 1)]
        with self.assertRaises(ValueError):
            phone.launch(phone.Settings(connection="Wi-Fi"), "host:5555")
        self.assertEqual(run.call_count, 2)

    def test_view_only_and_phone_audio_are_explicit(self):
        command = phone.scrcpy_command(phone.Settings(control=False, quality=2), "usb-one")
        self.assertIn("--no-control", command)
        self.assertIn("--no-audio", command)
        self.assertIn("--max-size=800", command)
        self.assertIn("--max-fps=30", command)
        self.assertEqual(command[1:3], ["--serial", "usb-one"])
        computer_audio = phone.scrcpy_command(phone.Settings(audio=1), "usb-one")
        self.assertIn("--audio-source=output", computer_audio)
        self.assertIn("--require-audio", computer_audio)
        self.assertNotIn("--no-control", computer_audio)

    @mock.patch.object(phone.subprocess, "run")
    def test_pactl_audio_streams_reads_json_and_ignores_bad_entries(self, run):
        run.return_value = result(json.dumps([
            {"index": 4, "mute": True, "properties": {
                "application.name": "scrcpy", "application.process.id": "222"}},
            {"index": 5, "mute": False, "properties": {"application.name": "Firefox"}},
            {"index": "bad", "mute": True, "properties": {"application.name": "scrcpy"}},
            {"index": 6, "mute": True},
        ]))
        self.assertEqual(phone.pactl_audio_streams(), {
            4: ("scrcpy", True, 222), 5: ("Firefox", False, None),
        })
        self.assertEqual(run.call_args.args[0], [
            "pactl", "-f", "json", "list", "sink-inputs",
        ])

    @mock.patch.object(phone.subprocess, "run")
    @mock.patch.object(phone, "pactl_audio_streams")
    def test_unmute_reclaims_only_the_new_scrcpy_stream(self, streams, run):
        streams.side_effect = [
            {10: ("scrcpy", True, None), 11: ("Firefox", True, None)},
            {10: ("scrcpy", True, None), 11: ("Firefox", True, None),
             12: ("scrcpy", True, None)},
        ]
        stop = mock.Mock()
        stop.is_set.return_value = False
        self.assertTrue(phone.unmute_new_scrcpy_audio({10}, stop, timeout=5))
        run.assert_called_once_with(
            ["pactl", "set-sink-input-mute", "12", "0"],
            capture_output=True, text=True, timeout=3, check=False,
        )

    @mock.patch.object(phone.subprocess, "run")
    @mock.patch.object(phone, "pactl_audio_streams")
    def test_unmute_matches_the_scrcpy_child_pid_when_available(self, streams, run):
        streams.side_effect = [
            {10: ("scrcpy", True, None)},
            {10: ("scrcpy", True, None), 12: ("scrcpy", True, 999),
             13: ("scrcpy", True, 222)},
        ]
        process = mock.Mock(pid=222)
        process.poll.return_value = None
        stop = mock.Mock()
        stop.is_set.return_value = False
        self.assertTrue(phone.unmute_new_scrcpy_audio({10}, stop, process, timeout=5))
        run.assert_called_once_with(
            ["pactl", "set-sink-input-mute", "13", "0"],
            capture_output=True, text=True, timeout=3, check=False,
        )

    @mock.patch.object(phone.subprocess, "run")
    @mock.patch.object(phone, "pactl_audio_streams")
    def test_already_audible_new_stream_is_left_alone(self, streams, run):
        streams.return_value = {
            10: ("scrcpy", True, None), 12: ("scrcpy", False, None),
        }
        stop = mock.Mock()
        stop.is_set.return_value = False
        self.assertTrue(phone.unmute_new_scrcpy_audio({10}, stop, timeout=5))
        run.assert_not_called()

    @mock.patch.object(phone.shutil, "which", return_value="/usr/bin/pactl")
    @mock.patch.object(phone, "run_scrcpy_with_audio", return_value=7)
    @mock.patch.object(phone.subprocess, "run")
    def test_computer_audio_uses_the_unmuting_runner(self, run, audio_run, _which):
        run.return_value = result("device\n")
        settings = phone.Settings(serial="usb-one", audio=1)
        self.assertEqual(phone.launch(settings, "usb-one"), 7)
        audio_run.assert_called_once()
        self.assertEqual(audio_run.call_args.args[0][0], "scrcpy")

    @mock.patch.object(phone, "run_scrcpy_with_audio")
    @mock.patch.object(phone.subprocess, "run")
    def test_phone_audio_keeps_the_plain_scrcpy_path(self, run, audio_run):
        run.side_effect = [result("device\n"), result(returncode=0)]
        self.assertEqual(phone.launch(phone.Settings(serial="usb-one"), "usb-one"), 0)
        audio_run.assert_not_called()

    @mock.patch.object(phone, "pactl_audio_streams", return_value=None)
    @mock.patch.object(phone.subprocess, "run")
    def test_audio_runner_falls_back_when_pactl_state_is_unavailable(self, run, _streams):
        run.return_value = result(returncode=3)
        self.assertEqual(phone.run_scrcpy_with_audio(["scrcpy"]), 3)

    @mock.patch.object(phone, "unmute_new_scrcpy_audio")
    @mock.patch.object(phone, "pactl_audio_streams", return_value={4: ("scrcpy", True, None)})
    @mock.patch.object(phone.subprocess, "Popen")
    def test_audio_runner_watches_the_stream_until_scrcpy_exits(self, popen, _streams, watcher):
        process = mock.Mock()
        process.wait.return_value = 0
        popen.return_value = process
        self.assertEqual(phone.run_scrcpy_with_audio(["scrcpy"]), 0)
        watcher.assert_called_once()
        self.assertEqual(watcher.call_args.args[0], {4})
        popen.assert_called_once_with(["scrcpy"])
        process.wait.assert_called_once()

    @mock.patch.object(phone.subprocess, "run")
    def test_scrcpy_failure_is_returned(self, run):
        run.side_effect = [result("device\n"), result(returncode=2)]
        self.assertEqual(phone.launch(phone.Settings(serial="usb-one"), "usb-one"), 2)


if __name__ == "__main__":
    unittest.main()
