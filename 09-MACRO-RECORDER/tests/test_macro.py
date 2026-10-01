#!/usr/bin/env python3

from __future__ import annotations

import importlib.util
import json
import os
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock


ROOT = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("yesko_macro", ROOT / "lib/yesko_macro.py")
assert SPEC and SPEC.loader
macro = importlib.util.module_from_spec(SPEC)
sys.modules[SPEC.name] = macro
SPEC.loader.exec_module(macro)


def gesture(fingers: int, dx: int, dy: int, duration_ms: int = 400) -> str | None:
    detector = macro.TouchGestureDetector(0, 1000, 0, 1000)
    started = 1_000_000_000
    for slot in range(fingers):
        detector.feed(macro.ABS_MT_SLOT, slot, started)
        detector.feed(macro.ABS_MT_TRACKING_ID, slot + 10, started)
        detector.feed(macro.ABS_MT_POSITION_X, 500, started)
        detector.feed(macro.ABS_MT_POSITION_Y, 500, started)
    action = None
    ended = started + duration_ms * 1_000_000
    for slot in range(fingers):
        detector.feed(macro.ABS_MT_SLOT, slot, ended)
        detector.feed(macro.ABS_MT_POSITION_X, 500 + dx, ended)
        detector.feed(macro.ABS_MT_POSITION_Y, 500 + dy, ended)
        action = detector.feed(macro.ABS_MT_TRACKING_ID, -1, ended) or action
    return action


class MacroTests(unittest.TestCase):
    def test_touchpad_actions_are_semantic(self) -> None:
        self.assertIsNone(gesture(4, 0, 0, 180))
        self.assertEqual(gesture(4, -150, 10), "workspace_next")
        self.assertEqual(gesture(4, 150, 10), "workspace_previous")
        self.assertEqual(gesture(3, 5, -100), "special_previous")
        self.assertEqual(gesture(3, 5, 100), "special_toggle")
        self.assertEqual(gesture(4, 5, 100), "lock_session")
        self.assertIsNone(gesture(4, 20, 20, 500))

    def test_control_tail_and_stuck_keys_are_safe(self) -> None:
        events = [
            {"at_us": 10, "type": "key", "code": 30, "value": 1},
            {"at_us": 20, "type": "key", "code": 30, "value": 0},
            {"at_us": 30, "type": "key", "code": macro.KEY_LEFTALT, "value": 1},
        ]
        trimmed = macro.trim_control_tail(events)
        self.assertEqual(len(trimmed), 2)
        unbalanced = [{"at_us": 10, "type": "key", "code": 42, "value": 1}]
        balanced = macro.balance_releases(unbalanced, 50)
        self.assertEqual(balanced[-1], {"at_us": 50, "type": "key", "code": 42, "value": 0})

    def test_cursor_path_is_sampled_and_duplicate_positions_are_coalesced(self) -> None:
        events = []
        previous = macro.append_cursor_move(events, 0, (100, 200), None)
        previous = macro.append_cursor_move(events, 10, (100, 200), previous)
        previous = macro.append_cursor_move(events, 20, (101.4, 202.6), previous)
        self.assertEqual(previous, (101, 203))
        self.assertEqual(events, [
            {"at_us": 0, "type": "move", "x": 100, "y": 200},
            {"at_us": 20, "type": "move", "x": 101, "y": 203},
        ])
        item = {
            "version": macro.SCHEMA_VERSION, "slot": 5, "name": "Cursor path", "duration_us": 20,
            "events": events,
        }
        macro.validate_macro(item)
        self.assertEqual(macro.CURSOR_SAMPLE_HZ, 60)

    def test_cursor_path_replays_before_the_click(self) -> None:
        saved = {
            "version": macro.SCHEMA_VERSION, "slot": 5, "name": "Drag", "duration_us": 20,
            "monitor_topology": [{"name": "test"}],
            "events": [
                {"at_us": 0, "type": "move", "x": 10, "y": 20},
                {"at_us": 2, "type": "key", "code": 0x14A, "value": 1},
                {"at_us": 5, "type": "move", "x": 30, "y": 40},
                {"at_us": 10, "type": "button", "button": "left", "value": 1, "x": 30, "y": 40},
                {"at_us": 20, "type": "button", "button": "left", "value": 0},
            ],
        }

        class FakeControl:
            def __init__(self, _state: str, _slot: int) -> None:
                pass

            def close(self) -> None:
                pass

        with tempfile.TemporaryDirectory() as temp, mock.patch.dict(os.environ, {
            "YESKO_MACRO_RUNTIME": str(Path(temp) / "runtime"),
        }, clear=False), mock.patch.object(macro, "load_macro", return_value=saved), \
                mock.patch.object(macro, "monitor_topology", return_value=[{"name": "test"}]), \
                mock.patch.object(macro, "ControlSocket", FakeControl), \
                mock.patch.object(macro, "VirtualInput") as virtual_type, \
                mock.patch.object(macro, "CursorFocusTracker") as focus_type, \
                mock.patch.object(macro, "_wait_until"), \
                mock.patch.object(macro, "hypr_cursor_move") as cursor_move, \
                mock.patch.object(macro, "notify"):
            self.assertEqual(macro.play_macro(5), 0)
            cursor_move.assert_has_calls([
                mock.call(10, 20),
                mock.call(30, 40),
                mock.call(30, 40),
            ])
            focus_type.return_value.follow.assert_called_once_with(30, 40)
            virtual_type.return_value.key.assert_not_called()
            virtual_type.return_value.button.assert_has_calls([
                mock.call("left", 1),
                mock.call("left", 0),
            ])

    def test_hyprland_lua_dispatch_expressions_are_typed(self) -> None:
        with mock.patch.object(macro, "hypr_dispatch") as dispatch:
            macro.hypr_cursor_move(10, 20)
            macro.hypr_window_focus("0xabc")
            macro.hypr_workspace_focus("e+1")
        dispatch.assert_has_calls([
            mock.call("hl.dsp.cursor.move({ x = 10, y = 20 })"),
            mock.call('hl.dsp.focus({ window = "address:0xabc" })'),
            mock.call('hl.dsp.focus({ workspace = "e+1" })'),
        ])

    def test_cursor_focus_tracker_matches_follow_mouse_regions(self) -> None:
        monitors = [{
            "x": 0, "y": 0, "width": 1920, "height": 1080, "scale": 1.25,
            "transform": 0, "activeWorkspace": {"id": 2}, "specialWorkspace": {"id": 0},
        }]
        clients = [
            {
                "address": "0xleft", "mapped": True, "hidden": False, "acceptsInput": True,
                "at": [21, 21], "size": [741, 822], "workspace": {"id": 2},
                "floating": False, "fullscreen": 0, "focusHistoryID": 0,
            },
            {
                "address": "0xright", "mapped": True, "hidden": False, "acceptsInput": True,
                "at": [774, 21], "size": [741, 822], "workspace": {"id": 2},
                "floating": False, "fullscreen": 0, "focusHistoryID": 1,
            },
        ]

        def response(request: str):
            return {
                "j/getoption input:follow_mouse": {"int": 1},
                "j/monitors": monitors,
                "j/clients": clients,
            }[request]

        with mock.patch.object(macro, "hypr_json", side_effect=response), \
                mock.patch.object(macro.time, "monotonic_ns", return_value=1_000_000_000), \
                mock.patch.object(macro, "hypr_window_focus") as focus:
            tracker = macro.CursorFocusTracker()
            tracker.follow(500, 350)
            focus.assert_not_called()
            tracker.follow(1100, 350)
            focus.assert_called_once_with("0xright")

    def test_cursor_focus_tracker_respects_disabled_follow_mouse(self) -> None:
        with mock.patch.object(macro, "hypr_json", return_value={"int": 0}), \
                mock.patch.object(macro, "hypr_window_focus") as focus:
            tracker = macro.CursorFocusTracker()
            tracker.follow(100, 100)
            focus.assert_not_called()

    def test_v1_store_migrates_atomically_to_per_slot_v2_storage(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            state = Path(temp) / "state/slots.json"
            runtime = Path(temp) / "runtime"
            payload = {"version": macro.LEGACY_SCHEMA_VERSION, "slots": {}}
            payload["slots"]["5"] = {
                "version": macro.LEGACY_SCHEMA_VERSION, "slot": 5, "name": "Open Codex",
                "created_at": "now", "updated_at": "now", "duration_us": 100,
                "monitor_topology": [],
                "events": [{"at_us": 100, "type": "key", "code": 30, "value": 1}],
            }
            macro.atomic_json(state, payload)
            with mock.patch.dict(os.environ, {
                "YESKO_MACRO_STATE": str(state),
                "YESKO_MACRO_RUNTIME": str(runtime),
            }, clear=False):
                status = macro.status_payload()
                self.assertEqual([item["slot"] for item in status["slots"]], [5, 6, 7, 8, 9, 0])
                self.assertEqual(status["slots"][0]["name"], "Open Codex")
                self.assertFalse(status["slots"][1]["saved"])
                index_file = state.parent / "index.json"
                backup_file = state.parent / "slots.v1.backup.json"
                index = json.loads(index_file.read_text())
                self.assertEqual(index["version"], macro.SCHEMA_VERSION)
                self.assertEqual(index["event_format"], macro.EVENT_FORMAT)
                self.assertTrue(backup_file.is_file())
                self.assertFalse(state.exists())
                artifact = state.parent / index["slots"]["5"]["file"]
                artifact_before = artifact.read_bytes()
                artifact_name = artifact.name
                self.assertEqual(artifact.stat().st_mode & 0o777, 0o600)
                self.assertEqual(macro.load_macro(5)["events"], payload["slots"]["5"]["events"])
                renamed = macro.rename_macro(5, "Codex terminals")
                self.assertEqual(renamed["name"], "Codex terminals")
                renamed_index = json.loads(index_file.read_text())
                self.assertEqual(renamed_index["slots"]["5"]["file"], f"slots/{artifact_name}")
                self.assertEqual(artifact.read_bytes(), artifact_before)
                macro.delete_macro(5)
                self.assertEqual(macro.load_store()["slots"], {})
                self.assertFalse(artifact.exists())
                self.assertEqual(index_file.stat().st_mode & 0o777, 0o600)
                self.assertEqual(backup_file.stat().st_mode & 0o777, 0o600)
                self.assertEqual(state.parent.stat().st_mode & 0o777, 0o700)

    def test_v2_checksum_rejects_modified_slot_artifact(self) -> None:
        with tempfile.TemporaryDirectory() as temp, mock.patch.dict(os.environ, {
            "YESKO_MACRO_STATE": str(Path(temp) / "state/slots.json"),
            "YESKO_MACRO_RUNTIME": str(Path(temp) / "runtime"),
        }, clear=False):
            saved = {
                "version": macro.SCHEMA_VERSION, "slot": 5, "name": "Protected",
                "created_at": "now", "updated_at": "now", "duration_us": 10,
                "monitor_topology": [],
                "events": [{"at_us": 10, "type": "move", "x": 1, "y": 2}],
            }
            metadata = macro.save_macro(saved)
            artifact = macro.state_root() / metadata["file"]
            corrupted = bytearray(artifact.read_bytes())
            corrupted[-1] ^= 0x01
            artifact.write_bytes(corrupted)
            with self.assertRaisesRegex(macro.MacroError, "checksum failed"):
                macro.load_macro(5)

    def test_compact_event_stream_round_trip(self) -> None:
        events = [
            {"at_us": 0, "type": "move", "x": 10, "y": 20},
            {"at_us": 5, "type": "key", "code": 30, "value": 1},
            {"at_us": 7, "type": "button", "button": "left", "value": 1, "x": 10, "y": 20},
            {"at_us": 9, "type": "button", "button": "left", "value": 0},
            {"at_us": 15, "type": "action", "action": "workspace_next"},
        ]
        encoded = macro.encode_events(events)
        self.assertEqual(encoded[1][0], 5)
        self.assertEqual(encoded[2][0], 2)
        self.assertEqual(macro.decode_events(encoded), events)

        many_moves = [
            {"at_us": index * 16667, "type": "move", "x": 500 + index % 300, "y": 300 + index % 200}
            for index in range(3600)
        ]
        item = {
            "version": macro.SCHEMA_VERSION, "slot": 5, "name": "Compressed path",
            "created_at": "now", "updated_at": "now",
            "duration_us": many_moves[-1]["at_us"], "monitor_topology": [], "events": many_moves,
        }
        compressed, _relative, _metadata = macro._artifact_for_macro(item)
        legacy_size = len(json.dumps(many_moves, indent=2).encode())
        self.assertLess(len(compressed), legacy_size // 5)

    def test_schema_rejects_unknown_actions_and_slots(self) -> None:
        with self.assertRaises(macro.MacroError):
            macro.validate_slot(4)
        invalid = {
            "version": macro.SCHEMA_VERSION, "slot": 5, "name": "Bad", "duration_us": 1,
            "events": [{"at_us": 0, "type": "action", "action": "window_ready"}],
        }
        with self.assertRaises(macro.MacroError):
            macro.validate_macro(invalid)

    def test_numpad_shortcuts_are_unique_atomic_and_dispatch_saved_slot(self) -> None:
        with tempfile.TemporaryDirectory() as temp, mock.patch.dict(os.environ, {
            "YESKO_MACRO_STATE": str(Path(temp) / "state/slots.json"),
            "YESKO_MACRO_RUNTIME": str(Path(temp) / "runtime"),
        }, clear=False):
            saved = {
                "version": macro.SCHEMA_VERSION, "slot": 5, "name": "Launch", "duration_us": 0,
                "created_at": "now", "updated_at": "now", "monitor_topology": [], "events": [],
            }
            macro.save_macro(saved)
            configured = macro.configure_macro(5, "Launch", "3")
            self.assertEqual(configured["shortcut"], "Alt+Num3")
            status = macro.status_payload()
            self.assertEqual(status["slots"][0]["numpad"], "3")
            self.assertEqual(status["slots"][0]["shortcut"], "Alt+Num3")
            with self.assertRaisesRegex(macro.MacroError, "already assigned"):
                macro.configure_macro(6, "Other", "3")
            with mock.patch.object(macro, "play_macro", return_value=0) as play:
                self.assertEqual(macro.play_hotkey("3"), 0)
                play.assert_called_once_with(5)
                self.assertEqual(macro.play_hotkey("4"), 0)
            macro.delete_macro(5)
            self.assertEqual(macro.status_payload()["slots"][0]["shortcut"], "No shortcut")


if __name__ == "__main__":
    unittest.main()
