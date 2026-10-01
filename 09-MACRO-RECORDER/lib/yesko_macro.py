#!/usr/bin/env python3
"""Timed keyboard, cursor, click, and semantic touchpad macros for Hyprland."""

from __future__ import annotations

import argparse
import errno
import fcntl
import gzip
import glob
import hashlib
import json
import os
import re
import select
import signal
import socket
import struct
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable


SCHEMA_VERSION = 2
LEGACY_SCHEMA_VERSION = 1
EVENT_FORMAT = "delta-json-gzip-v1"
MAX_COMPRESSED_EVENT_BYTES = 64 * 1024 * 1024
MAX_EXPANDED_EVENT_BYTES = 256 * 1024 * 1024
SLOTS = (5, 6, 7, 8, 9, 0)
EV_SYN, EV_KEY, EV_REL, EV_ABS = 0, 1, 2, 3
SYN_REPORT, REL_X, REL_Y = 0, 0, 1
ABS_MT_SLOT, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TRACKING_ID = 0x2F, 0x35, 0x36, 0x39
BTN_LEFT, BTN_RIGHT, BTN_MIDDLE = 0x110, 0x111, 0x112
POINTER_BUTTONS = {BTN_LEFT: "left", BTN_RIGHT: "right", BTN_MIDDLE: "middle"}
# Raw touchpad contact state is reported as EV_KEY too, but these are not
# keyboard presses and must never be injected through the virtual keyboard.
TOUCH_STATE_KEYS = {0x145, 0x148, 0x14A, 0x14D, 0x14E, 0x14F}
KEY_LEFTALT, KEY_RIGHTALT, KEY_F9 = 56, 100, 67
ALT_KEYS = {KEY_LEFTALT, KEY_RIGHTALT}
MACRO_NUMBER_KEYS = {6, 7, 8, 9, 10, 11}  # physical 5, 6, 7, 8, 9, 0
INPUT_EVENT = struct.Struct("llHHi")
INPUT_ID = (0x03, 0x5945, 0x534B, 1)
KEY_MAX = 0x2FF
UI_SET_EVBIT = 0x40045564
UI_SET_KEYBIT = 0x40045565
UI_SET_RELBIT = 0x40045566
UI_DEV_CREATE = 0x5501
UI_DEV_DESTROY = 0x5502
CURSOR_SAMPLE_HZ = 60
CURSOR_SAMPLE_INTERVAL_NS = 1_000_000_000 // CURSOR_SAMPLE_HZ
FOCUS_REGION_REFRESH_NS = 100_000_000


class MacroError(RuntimeError):
    pass


class PlaybackAborted(RuntimeError):
    pass


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def state_path() -> Path:
    override = os.environ.get("YESKO_MACRO_STATE")
    return Path(override).expanduser() if override else Path.home() / ".local/state/yesko/macro-recorder/slots.json"


def state_root(legacy_path: Path | None = None) -> Path:
    return (legacy_path or state_path()).parent


def index_path(legacy_path: Path | None = None) -> Path:
    return state_root(legacy_path) / "index.json"


def slot_directory(legacy_path: Path | None = None) -> Path:
    return state_root(legacy_path) / "slots"


def runtime_dir() -> Path:
    override = os.environ.get("YESKO_MACRO_RUNTIME")
    if override:
        return Path(override).expanduser()
    base = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
    return base / "yesko/macro-recorder"


def _secure_parent(path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    try:
        path.parent.chmod(0o700)
    except OSError:
        pass


def _fsync_directory(path: Path) -> None:
    try:
        fd = os.open(path, os.O_RDONLY | os.O_DIRECTORY | os.O_CLOEXEC)
    except OSError:
        return
    try:
        os.fsync(fd)
    finally:
        os.close(fd)


def atomic_bytes(path: Path, payload: bytes, mode: int = 0o600) -> None:
    _secure_parent(path)
    fd, temporary_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temporary = Path(temporary_name)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(payload)
            handle.flush()
            os.fsync(handle.fileno())
        temporary.chmod(mode)
        os.replace(temporary, path)
        _fsync_directory(path.parent)
    finally:
        temporary.unlink(missing_ok=True)


def atomic_json(path: Path, payload: dict[str, Any], mode: int = 0o600) -> None:
    encoded = (json.dumps(payload, ensure_ascii=False, indent=2) + "\n").encode("utf-8")
    atomic_bytes(path, encoded, mode)


def validate_slot(value: int | str) -> int:
    try:
        slot = int(value)
    except (TypeError, ValueError) as error:
        raise MacroError("macro slot must be one of 5, 6, 7, 8, 9, 0") from error
    if slot not in SLOTS:
        raise MacroError("macro slot must be one of 5, 6, 7, 8, 9, 0")
    return slot


def validate_name(value: str) -> str:
    name = " ".join(str(value).split()).strip()
    if not name:
        raise MacroError("macro name is required")
    if len(name) > 80:
        raise MacroError("macro name must be 80 characters or fewer")
    return name


def empty_store() -> dict[str, Any]:
    return {"version": SCHEMA_VERSION, "slots": {}}


def empty_index() -> dict[str, Any]:
    return {"version": SCHEMA_VERSION, "event_format": EVENT_FORMAT, "slots": {}, "hotkeys": {}}


def _read_json(path: Path, description: str) -> Any:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise MacroError(f"{description} could not be read: {error}") from error


def validate_index(payload: Any) -> None:
    if (
        not isinstance(payload, dict)
        or payload.get("version") != SCHEMA_VERSION
        or payload.get("event_format") != EVENT_FORMAT
        or not isinstance(payload.get("slots"), dict)
    ):
        raise MacroError("macro index has an unsupported schema")
    hotkeys = payload.setdefault("hotkeys", {})
    if not isinstance(hotkeys, dict):
        raise MacroError("macro hotkey mapping is invalid")
    used: set[str] = set()
    for key, number in hotkeys.items():
        validate_slot(key)
        if not isinstance(number, str) or re.fullmatch(r"[0-9]", number) is None:
            raise MacroError("macro numpad shortcut is invalid")
        if number in used:
            raise MacroError("macro numpad shortcut is assigned more than once")
        used.add(number)
    for key, item in payload["slots"].items():
        slot = validate_slot(key)
        if not isinstance(item, dict) or validate_slot(item.get("slot")) != slot:
            raise MacroError("macro index slot metadata is invalid")
        validate_name(item.get("name", ""))
        if not isinstance(item.get("duration_us"), int) or item["duration_us"] < 0:
            raise MacroError("macro index duration is invalid")
        if not isinstance(item.get("event_count"), int) or item["event_count"] < 0:
            raise MacroError("macro index event count is invalid")
        relative = item.get("file")
        expected = rf"slots/{slot}-[0-9a-f]{{64}}\.json\.gz"
        if not isinstance(relative, str) or re.fullmatch(expected, relative) is None:
            raise MacroError("macro index file reference is invalid")
        if not isinstance(item.get("sha256"), str) or re.fullmatch(r"[0-9a-f]{64}", item["sha256"]) is None:
            raise MacroError("macro index checksum is invalid")
        if (
            not isinstance(item.get("compressed_bytes"), int)
            or not 0 < item["compressed_bytes"] <= MAX_COMPRESSED_EVENT_BYTES
        ):
            raise MacroError("macro index compressed size is invalid")
        if not isinstance(item.get("monitor_topology"), list):
            raise MacroError("macro index monitor topology is invalid")
        for field_name in ("created_at", "updated_at"):
            if not isinstance(item.get(field_name), str) or not item[field_name]:
                raise MacroError(f"macro index {field_name} is invalid")


def validate_macro(item: Any) -> None:
    if not isinstance(item, dict) or item.get("version") not in {LEGACY_SCHEMA_VERSION, SCHEMA_VERSION}:
        raise MacroError("saved macro has an unsupported schema")
    validate_slot(item.get("slot"))
    validate_name(item.get("name", ""))
    if not isinstance(item.get("duration_us"), int) or item["duration_us"] < 0:
        raise MacroError("saved macro duration is invalid")
    events = item.get("events")
    if not isinstance(events, list):
        raise MacroError("saved macro events are invalid")
    previous = -1
    for event in events:
        if not isinstance(event, dict) or not isinstance(event.get("at_us"), int) or event["at_us"] < previous:
            raise MacroError("saved macro event timing is invalid")
        previous = event["at_us"]
        kind = event.get("type")
        if kind == "key":
            if not isinstance(event.get("code"), int) or event.get("value") not in (0, 1, 2):
                raise MacroError("saved keyboard event is invalid")
        elif kind == "move":
            if not isinstance(event.get("x"), int) or not isinstance(event.get("y"), int):
                raise MacroError("saved cursor movement is invalid")
        elif kind == "button":
            if event.get("button") not in POINTER_BUTTONS.values() or event.get("value") not in (0, 1):
                raise MacroError("saved pointer event is invalid")
            if event["value"] == 1 and (not isinstance(event.get("x"), int) or not isinstance(event.get("y"), int)):
                raise MacroError("saved pointer coordinates are invalid")
        elif kind == "action":
            if event.get("action") not in {
                "workspace_previous", "workspace_next", "special_previous",
                "special_toggle", "lock_session", "screen_to_text",
            }:
                raise MacroError("saved semantic action is invalid")
        else:
            raise MacroError("saved macro event type is invalid")
    if events and events[-1]["at_us"] > item["duration_us"]:
        raise MacroError("saved macro event exceeds its duration")


def encode_events(events: list[dict[str, Any]]) -> list[list[Any]]:
    encoded: list[list[Any]] = []
    previous_at = 0
    for event in events:
        at_us = event["at_us"]
        delta = at_us - previous_at
        previous_at = at_us
        kind = event["type"]
        if kind == "move":
            encoded.append([delta, "m", event["x"], event["y"]])
        elif kind == "key":
            encoded.append([delta, "k", event["code"], event["value"]])
        elif kind == "button":
            row: list[Any] = [delta, "b", event["button"], event["value"]]
            if event["value"] == 1:
                row.extend([event["x"], event["y"]])
            encoded.append(row)
        else:
            encoded.append([delta, "a", event["action"]])
    return encoded


def decode_events(rows: Any) -> list[dict[str, Any]]:
    if not isinstance(rows, list):
        raise MacroError("compressed macro event stream is invalid")
    events: list[dict[str, Any]] = []
    at_us = 0
    for row in rows:
        if not isinstance(row, list) or len(row) < 3 or not isinstance(row[0], int) or row[0] < 0:
            raise MacroError("compressed macro event row is invalid")
        at_us += row[0]
        kind = row[1]
        if kind == "m" and len(row) == 4:
            event = {"at_us": at_us, "type": "move", "x": row[2], "y": row[3]}
        elif kind == "k" and len(row) == 4:
            event = {"at_us": at_us, "type": "key", "code": row[2], "value": row[3]}
        elif kind == "b" and len(row) in {4, 6}:
            event = {"at_us": at_us, "type": "button", "button": row[2], "value": row[3]}
            if len(row) == 6:
                event.update({"x": row[4], "y": row[5]})
        elif kind == "a" and len(row) == 3:
            event = {"at_us": at_us, "type": "action", "action": row[2]}
        else:
            raise MacroError("compressed macro event type is invalid")
        events.append(event)
    return events


def _artifact_for_macro(macro: dict[str, Any]) -> tuple[bytes, str, dict[str, Any]]:
    validate_macro(macro)
    slot = validate_slot(macro["slot"])
    payload = {
        "version": SCHEMA_VERSION,
        "slot": slot,
        "events": encode_events(macro["events"]),
    }
    raw = json.dumps(payload, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    compressed = gzip.compress(raw, compresslevel=6, mtime=0)
    if len(compressed) > MAX_COMPRESSED_EVENT_BYTES:
        raise MacroError("macro event stream exceeds the compressed safety limit")
    checksum = hashlib.sha256(compressed).hexdigest()
    relative = f"slots/{slot}-{checksum}.json.gz"
    metadata = {
        "slot": slot,
        "name": validate_name(macro["name"]),
        "created_at": str(macro["created_at"]),
        "updated_at": str(macro["updated_at"]),
        "duration_us": int(macro["duration_us"]),
        "event_count": len(macro["events"]),
        "monitor_topology": macro.get("monitor_topology", []),
        "file": relative,
        "sha256": checksum,
        "compressed_bytes": len(compressed),
    }
    return compressed, relative, metadata


def _write_artifact(root: Path, compressed: bytes, relative: str, checksum: str) -> None:
    target = root / relative
    if target.exists():
        try:
            if hashlib.sha256(target.read_bytes()).hexdigest() == checksum:
                return
        except OSError:
            pass
    atomic_bytes(target, compressed)


def _cleanup_artifacts(index: dict[str, Any], legacy_path: Path | None = None) -> None:
    directory = slot_directory(legacy_path)
    if not directory.is_dir():
        return
    referenced = {item["file"] for item in index["slots"].values()}
    changed = False
    for path in directory.glob("*.json.gz"):
        relative = str(path.relative_to(state_root(legacy_path)))
        if relative not in referenced:
            try:
                path.unlink()
                changed = True
            except OSError:
                pass
    if changed:
        _fsync_directory(directory)


def _archive_legacy(path: Path) -> Path:
    candidate = path.with_name(f"{path.stem}.v1.backup{path.suffix}")
    counter = 1
    while candidate.exists():
        candidate = path.with_name(f"{path.stem}.v1.backup-{counter}{path.suffix}")
        counter += 1
    try:
        os.replace(path, candidate)
        candidate.chmod(0o600)
        _fsync_directory(path.parent)
    except OSError as error:
        raise MacroError(f"legacy macro backup could not be created: {error}") from error
    return candidate


def _read_legacy(path: Path) -> dict[str, Any]:
    payload = _read_json(path, "legacy macro store")
    if not isinstance(payload, dict) or payload.get("version") != LEGACY_SCHEMA_VERSION or not isinstance(payload.get("slots"), dict):
        raise MacroError("legacy macro store has an unsupported schema")
    normalized = empty_store()
    for key, item in payload["slots"].items():
        slot = validate_slot(key)
        validate_macro(item)
        macro = dict(item)
        macro["version"] = SCHEMA_VERSION
        macro["slot"] = slot
        normalized["slots"][str(slot)] = macro
    return normalized


def _migrate_legacy(path: Path) -> dict[str, Any]:
    store = _read_legacy(path)
    index = empty_index()
    root = state_root(path)
    for key, macro in store["slots"].items():
        compressed, relative, metadata = _artifact_for_macro(macro)
        _write_artifact(root, compressed, relative, metadata["sha256"])
        index["slots"][key] = metadata
    validate_index(index)
    atomic_json(index_path(path), index)
    _archive_legacy(path)
    _cleanup_artifacts(index, path)
    return index


def load_index(legacy_path: Path | None = None) -> dict[str, Any]:
    legacy = legacy_path or state_path()
    target = index_path(legacy)
    if target.exists():
        payload = _read_json(target, "macro index")
        validate_index(payload)
        if legacy.exists():
            _archive_legacy(legacy)
        return payload
    if legacy.exists():
        return _migrate_legacy(legacy)
    return empty_index()


def _artifact_path(metadata: dict[str, Any], legacy_path: Path | None = None) -> Path:
    root = state_root(legacy_path).resolve()
    path = (root / metadata["file"]).resolve()
    try:
        path.relative_to(root)
    except ValueError as error:
        raise MacroError("macro slot file escapes the state directory") from error
    return path


def load_macro(slot: int, index: dict[str, Any] | None = None, legacy_path: Path | None = None) -> dict[str, Any] | None:
    slot = validate_slot(slot)
    index = index or load_index(legacy_path)
    metadata = index["slots"].get(str(slot))
    if not isinstance(metadata, dict):
        return None
    path = _artifact_path(metadata, legacy_path)
    try:
        if path.stat().st_size != metadata["compressed_bytes"]:
            raise MacroError(f"Macro {slot} slot size does not match its index")
        compressed = path.read_bytes()
    except OSError as error:
        raise MacroError(f"macro slot file could not be read: {error}") from error
    if hashlib.sha256(compressed).hexdigest() != metadata["sha256"]:
        raise MacroError(f"Macro {slot} slot checksum failed")
    try:
        with gzip.open(path, "rb") as handle:
            raw = handle.read(MAX_EXPANDED_EVENT_BYTES + 1)
    except (OSError, EOFError) as error:
        raise MacroError(f"Macro {slot} slot could not be decompressed: {error}") from error
    if len(raw) > MAX_EXPANDED_EVENT_BYTES:
        raise MacroError(f"Macro {slot} slot expands beyond the safety limit")
    try:
        payload = json.loads(raw)
    except json.JSONDecodeError as error:
        raise MacroError(f"Macro {slot} slot contains invalid JSON") from error
    if not isinstance(payload, dict) or payload.get("version") != SCHEMA_VERSION or payload.get("slot") != slot:
        raise MacroError(f"Macro {slot} slot has an unsupported schema")
    events = decode_events(payload.get("events"))
    macro = {
        "version": SCHEMA_VERSION,
        "slot": slot,
        "name": metadata["name"],
        "created_at": metadata["created_at"],
        "updated_at": metadata["updated_at"],
        "duration_us": metadata["duration_us"],
        "monitor_topology": metadata["monitor_topology"],
        "events": events,
    }
    validate_macro(macro)
    if len(events) != metadata["event_count"]:
        raise MacroError(f"Macro {slot} event count does not match its index")
    return macro


def save_macro(macro: dict[str, Any], legacy_path: Path | None = None) -> dict[str, Any]:
    legacy = legacy_path or state_path()
    index = load_index(legacy)
    key = str(validate_slot(macro.get("slot")))
    previous = index["slots"].get(key)
    if isinstance(previous, dict) and previous.get("created_at"):
        macro["created_at"] = previous["created_at"]
    compressed, relative, metadata = _artifact_for_macro(macro)
    _write_artifact(state_root(legacy), compressed, relative, metadata["sha256"])
    index["slots"][key] = metadata
    validate_index(index)
    atomic_json(index_path(legacy), index)
    _cleanup_artifacts(index, legacy)
    return metadata


def load_store(path: Path | None = None) -> dict[str, Any]:
    index = load_index(path)
    store = empty_store()
    for key in index["slots"]:
        macro = load_macro(validate_slot(key), index, path)
        if macro is not None:
            store["slots"][key] = macro
    return store


def notify(summary: str, body: str = "", *, urgency: str = "normal") -> None:
    if os.environ.get("YESKO_MACRO_NO_NOTIFY") == "1":
        return
    command = ["notify-send", "-a", "YESKO Macro Recorder", "-u", urgency, summary]
    if body:
        command.append(body)
    try:
        subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError:
        pass


def _session_values() -> dict[str, str]:
    values = {key: os.environ.get(key, "") for key in ("XDG_RUNTIME_DIR", "HYPRLAND_INSTANCE_SIGNATURE")}
    runtime = values["XDG_RUNTIME_DIR"] or f"/run/user/{os.getuid()}"
    cache = Path(runtime) / "yesko/hyprland-session.env"
    try:
        for line in cache.read_text(encoding="utf-8").splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                if key in values and not values[key]:
                    values[key] = value
    except OSError:
        pass
    values["XDG_RUNTIME_DIR"] = runtime
    return values


def hypr_socket_path() -> Path:
    override = os.environ.get("YESKO_HYPRLAND_SOCKET")
    if override:
        path = Path(override)
        if path.is_socket():
            return path
    values = _session_values()
    signature = values["HYPRLAND_INSTANCE_SIGNATURE"]
    if signature:
        path = Path(values["XDG_RUNTIME_DIR"]) / "hypr" / signature / ".socket.sock"
        if path.is_socket():
            return path
    matches = [Path(item) for item in glob.glob(str(Path(values["XDG_RUNTIME_DIR"]) / "hypr/*/.socket.sock"))]
    if len(matches) == 1:
        return matches[0]
    raise MacroError("active Hyprland IPC socket is unavailable")


def hypr_request(request: str, *, timeout: float = 0.25) -> str:
    connection = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    connection.settimeout(timeout)
    try:
        connection.connect(str(hypr_socket_path()))
        connection.sendall(request.encode())
        connection.shutdown(socket.SHUT_WR)
        chunks: list[bytes] = []
        while True:
            block = connection.recv(65536)
            if not block:
                break
            chunks.append(block)
            if sum(map(len, chunks)) > 1_000_000:
                raise MacroError("Hyprland IPC response was too large")
        return b"".join(chunks).decode(errors="replace")
    except OSError as error:
        raise MacroError(f"Hyprland IPC failed: {error}") from error
    finally:
        connection.close()


def hypr_json(request: str) -> Any:
    try:
        return json.loads(hypr_request(request))
    except json.JSONDecodeError as error:
        raise MacroError("Hyprland returned invalid JSON") from error


def monitor_topology() -> list[dict[str, Any]]:
    monitors = hypr_json("j/monitors")
    if not isinstance(monitors, list):
        raise MacroError("Hyprland monitor topology is unavailable")
    result = []
    for monitor in monitors:
        if not isinstance(monitor, dict) or monitor.get("disabled") is True:
            continue
        result.append({
            "name": str(monitor.get("name", "")),
            "x": int(monitor.get("x", 0)), "y": int(monitor.get("y", 0)),
            "width": int(monitor.get("width", 0)), "height": int(monitor.get("height", 0)),
            "scale": round(float(monitor.get("scale", 1)), 4),
            "transform": int(monitor.get("transform", 0)),
        })
    return sorted(result, key=lambda item: item["name"])


def cursor_position() -> tuple[int, int]:
    value = hypr_json("j/cursorpos")
    if not isinstance(value, dict) or not isinstance(value.get("x"), (int, float)) or not isinstance(value.get("y"), (int, float)):
        raise MacroError("Hyprland cursor position is unavailable")
    return round(value["x"]), round(value["y"])


def hypr_dispatch(expression: str) -> None:
    response = hypr_request(f"/dispatch {expression}")
    if response.strip().lower() not in {"ok", ""}:
        raise MacroError(f"Hyprland rejected {expression}: {response.strip()[:200]}")


def hypr_cursor_move(x: int, y: int) -> None:
    hypr_dispatch(f"hl.dsp.cursor.move({{ x = {int(x)}, y = {int(y)} }})")


def hypr_window_focus(address: str) -> None:
    selector = json.dumps(f"address:{address}", ensure_ascii=True)
    hypr_dispatch(f"hl.dsp.focus({{ window = {selector} }})")


def hypr_workspace_focus(workspace: str) -> None:
    selector = json.dumps(workspace, ensure_ascii=True)
    hypr_dispatch(f"hl.dsp.focus({{ workspace = {selector} }})")


@dataclass(frozen=True)
class FocusRegion:
    address: str
    workspace_id: int
    x: int
    y: int
    width: int
    height: int
    floating: bool
    fullscreen: bool
    history: int

    def contains(self, x: int, y: int) -> bool:
        return self.x <= x < self.x + self.width and self.y <= y < self.y + self.height


@dataclass(frozen=True)
class MonitorFocusLayers:
    x: int
    y: int
    width: int
    height: int
    workspace_ids: tuple[int, ...]

    def contains(self, x: int, y: int) -> bool:
        return self.x <= x < self.x + self.width and self.y <= y < self.y + self.height


class CursorFocusTracker:
    """Mirror Hyprland follow_mouse focus after absolute cursor playback."""

    def __init__(self) -> None:
        option = hypr_json("j/getoption input:follow_mouse")
        self.enabled = isinstance(option, dict) and option.get("int") == 1
        self.regions: list[FocusRegion] = []
        self.monitors: list[MonitorFocusLayers] = []
        self.active_address: str | None = None
        self.refreshed_ns = 0

    def _refresh(self, now_ns: int) -> None:
        monitors = hypr_json("j/monitors")
        clients = hypr_json("j/clients")
        if not isinstance(monitors, list) or not isinstance(clients, list):
            raise MacroError("Hyprland window geometry is unavailable")

        monitor_layers: list[MonitorFocusLayers] = []
        for monitor in monitors:
            if not isinstance(monitor, dict) or monitor.get("disabled") is True:
                continue
            scale = max(0.01, float(monitor.get("scale", 1)))
            width = round(float(monitor.get("width", 0)) / scale)
            height = round(float(monitor.get("height", 0)) / scale)
            if int(monitor.get("transform", 0)) % 2:
                width, height = height, width
            regular = monitor.get("activeWorkspace", {})
            special = monitor.get("specialWorkspace", {})
            regular_id = regular.get("id") if isinstance(regular, dict) else None
            special_id = special.get("id") if isinstance(special, dict) else None
            workspace_ids: list[int] = []
            if isinstance(special_id, int) and special_id != 0:
                workspace_ids.append(special_id)
            if isinstance(regular_id, int):
                workspace_ids.append(regular_id)
            monitor_layers.append(MonitorFocusLayers(
                x=int(monitor.get("x", 0)), y=int(monitor.get("y", 0)),
                width=width, height=height, workspace_ids=tuple(workspace_ids),
            ))

        regions: list[FocusRegion] = []
        active_address: str | None = None
        for client in clients:
            if (
                not isinstance(client, dict)
                or client.get("mapped") is not True
                or client.get("hidden") is True
                or client.get("acceptsInput") is False
            ):
                continue
            address = client.get("address")
            position, size = client.get("at"), client.get("size")
            workspace = client.get("workspace")
            if (
                not isinstance(address, str) or not address
                or not isinstance(position, list) or len(position) != 2
                or not isinstance(size, list) or len(size) != 2
                or not isinstance(workspace, dict) or not isinstance(workspace.get("id"), int)
            ):
                continue
            history = int(client.get("focusHistoryID", -1))
            if history == 0:
                active_address = address
            regions.append(FocusRegion(
                address=address, workspace_id=workspace["id"],
                x=int(position[0]), y=int(position[1]),
                width=int(size[0]), height=int(size[1]),
                floating=bool(client.get("floating")),
                fullscreen=bool(client.get("fullscreen")), history=history,
            ))

        self.monitors = monitor_layers
        self.regions = regions
        self.active_address = active_address
        self.refreshed_ns = now_ns

    def _target_at(self, x: int, y: int) -> FocusRegion | None:
        monitor = next((item for item in self.monitors if item.contains(x, y)), None)
        if monitor is None:
            return None
        for workspace_id in monitor.workspace_ids:
            candidates = [
                item for item in self.regions
                if item.workspace_id == workspace_id and item.contains(x, y)
            ]
            if not candidates:
                continue
            current = next((item for item in candidates if item.address == self.active_address), None)
            if current is not None:
                return current
            return min(candidates, key=lambda item: (
                not item.fullscreen, not item.floating,
                item.history if item.history >= 0 else 1_000_000,
            ))
        return None

    def follow(self, x: int, y: int) -> None:
        if not self.enabled:
            return
        now_ns = time.monotonic_ns()
        if not self.regions or now_ns - self.refreshed_ns >= FOCUS_REGION_REFRESH_NS:
            self._refresh(now_ns)
        target = self._target_at(int(x), int(y))
        if target is None or target.address == self.active_address:
            return
        hypr_window_focus(target.address)
        self.active_address = target.address


def parse_input_devices() -> list[tuple[str, str, bool]]:
    override = os.environ.get("YESKO_MACRO_INPUT_DEVICES")
    if override:
        return [(item, Path(item).name, "touchpad" in Path(item).name.lower()) for item in override.split(":") if item]
    try:
        text = Path("/proc/bus/input/devices").read_text(encoding="utf-8", errors="replace")
    except OSError as error:
        raise MacroError(f"input device list is unavailable: {error}") from error
    devices: list[tuple[str, str, bool]] = []
    for block in text.split("\n\n"):
        handler = re.search(r"^H: Handlers=(.*)$", block, re.MULTILINE)
        name_match = re.search(r'^N: Name="(.*)"$', block, re.MULTILINE)
        if not handler:
            continue
        event_match = re.search(r"\bevent\d+\b", handler.group(1))
        if not event_match:
            continue
        name = name_match.group(1) if name_match else event_match.group(0)
        if "YESKO Macro" in name:
            continue
        path = f"/dev/input/{event_match.group(0)}"
        devices.append((path, name, "touchpad" in name.lower()))
    return devices


def _ev_iocgabs(axis: int) -> int:
    return 0x80184540 + axis


def abs_range(fd: int, axis: int) -> tuple[int, int]:
    data = bytearray(24)
    try:
        fcntl.ioctl(fd, _ev_iocgabs(axis), data, True)
        _value, minimum, maximum, _fuzz, _flat, _resolution = struct.unpack("iiiiii", data)
        return minimum, maximum
    except OSError:
        return 0, 1


@dataclass
class TouchPoint:
    start_x: int | None = None
    start_y: int | None = None
    x: int | None = None
    y: int | None = None


@dataclass
class TouchGestureDetector:
    min_x: int = 0
    max_x: int = 1
    min_y: int = 0
    max_y: int = 1
    slot: int = 0
    active: dict[int, TouchPoint] = field(default_factory=dict)
    completed: list[TouchPoint] = field(default_factory=list)
    gesture_started_ns: int | None = None
    max_fingers: int = 0

    def feed(self, code: int, value: int, now_ns: int) -> str | None:
        if code == ABS_MT_SLOT:
            self.slot = value
            return None
        if code == ABS_MT_TRACKING_ID:
            if value >= 0:
                self.active[self.slot] = TouchPoint()
                if len(self.active) >= 3 and self.gesture_started_ns is None:
                    self.gesture_started_ns = now_ns
                    self.completed = []
                self.max_fingers = max(self.max_fingers, len(self.active))
                return None
            point = self.active.pop(self.slot, None)
            if point is not None and self.gesture_started_ns is not None:
                self.completed.append(point)
            if not self.active and self.gesture_started_ns is not None:
                return self._finish(now_ns)
            return None
        point = self.active.get(self.slot)
        if point is None:
            return None
        if code == ABS_MT_POSITION_X:
            point.x = value
            if point.start_x is None:
                point.start_x = value
        elif code == ABS_MT_POSITION_Y:
            point.y = value
            if point.start_y is None:
                point.start_y = value
        return None

    def _finish(self, now_ns: int) -> str | None:
        started = self.gesture_started_ns or now_ns
        points = [point for point in self.completed if None not in (point.start_x, point.start_y, point.x, point.y)]
        fingers = self.max_fingers
        self.gesture_started_ns = None
        self.max_fingers = 0
        self.completed = []
        if not points:
            return None
        dx = sum(int(point.x) - int(point.start_x) for point in points) / len(points)
        dy = sum(int(point.y) - int(point.start_y) for point in points) / len(points)
        range_x = max(1, self.max_x - self.min_x)
        range_y = max(1, self.max_y - self.min_y)
        dx_ratio, dy_ratio = dx / range_x, dy / range_y
        movement = max(abs(dx_ratio), abs(dy_ratio))
        elapsed_ms = (now_ns - started) / 1_000_000
        # The dedicated four-finger service emits the user's configured
        # shortcut through its virtual keyboard. Record those key events as-is;
        # assigning a second semantic action here would replay both the old OCR
        # action and the saved shortcut.
        if fingers == 4 and elapsed_ms <= 250 and movement <= 0.04:
            return None
        if fingers == 4 and abs(dx_ratio) >= 0.08 and abs(dx_ratio) > abs(dy_ratio):
            return "workspace_next" if dx_ratio < 0 else "workspace_previous"
        if abs(dy_ratio) >= 0.06 and abs(dy_ratio) > abs(dx_ratio):
            if fingers == 3:
                return "special_previous" if dy_ratio < 0 else "special_toggle"
            if fingers == 4 and dy_ratio > 0:
                return "lock_session"
        return None


@dataclass
class InputDevice:
    fd: int
    path: str
    name: str
    touch: TouchGestureDetector | None = None
    buffer: bytes = b""


def open_input_devices() -> list[InputDevice]:
    devices: list[InputDevice] = []
    failures: list[str] = []
    for path, name, is_touchpad in parse_input_devices():
        try:
            fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
        except OSError as error:
            if error.errno in (errno.EACCES, errno.EPERM):
                failures.append(path)
            continue
        touch = None
        if is_touchpad:
            min_x, max_x = abs_range(fd, ABS_MT_POSITION_X)
            min_y, max_y = abs_range(fd, ABS_MT_POSITION_Y)
            touch = TouchGestureDetector(min_x, max_x, min_y, max_y)
        devices.append(InputDevice(fd, path, name, touch))
    if not devices:
        detail = f" (permission denied: {', '.join(failures)})" if failures else ""
        raise MacroError(f"no readable input devices were found{detail}")
    return devices


def read_device_events(device: InputDevice) -> list[tuple[int, int, int]]:
    try:
        block = os.read(device.fd, INPUT_EVENT.size * 128)
    except BlockingIOError:
        return []
    if not block:
        raise MacroError(f"input device closed: {device.name}")
    data = device.buffer + block
    complete = len(data) - (len(data) % INPUT_EVENT.size)
    device.buffer = data[complete:]
    return [(kind, code, value) for _sec, _usec, kind, code, value in INPUT_EVENT.iter_unpack(data[:complete])]


class OperationLock:
    def __init__(self) -> None:
        root = runtime_dir()
        root.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.handle = (root / "operation.lock").open("a+")

    def __enter__(self) -> "OperationLock":
        try:
            fcntl.flock(self.handle.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as error:
            raise MacroError("another macro recording or playback is already active") from error
        return self

    def __exit__(self, *_args: Any) -> None:
        fcntl.flock(self.handle.fileno(), fcntl.LOCK_UN)
        self.handle.close()


class ControlSocket:
    def __init__(self, state: str, slot: int) -> None:
        root = runtime_dir()
        root.mkdir(parents=True, exist_ok=True, mode=0o700)
        self.path = root / "control.sock"
        self.status_path = root / "status.json"
        self.path.unlink(missing_ok=True)
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
        self.socket.bind(str(self.path))
        self.path.chmod(0o600)
        self.set_status(state, slot)

    def set_status(self, state: str, slot: int) -> None:
        atomic_json(self.status_path, {"version": 1, "pid": os.getpid(), "state": state, "slot": slot, "updated_at": utc_now()})

    def receive(self) -> str:
        try:
            return self.socket.recv(128).decode(errors="replace").strip()
        except BlockingIOError:
            return ""

    def close(self) -> None:
        self.socket.close()
        self.path.unlink(missing_ok=True)
        self.status_path.unlink(missing_ok=True)


def send_control(message: str) -> bool:
    path = runtime_dir() / "control.sock"
    client = socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM)
    try:
        client.sendto(message.encode(), str(path))
        return True
    except OSError:
        return False
    finally:
        client.close()


def relative_us(started_ns: int, now_ns: int | None = None) -> int:
    return max(0, ((now_ns or time.monotonic_ns()) - started_ns) // 1000)


def trim_control_tail(events: list[dict[str, Any]]) -> list[dict[str, Any]]:
    result = list(events)
    index = len(result) - 1
    while index >= 0:
        event = result[index]
        if event.get("type") == "move":
            index -= 1
            continue
        if event.get("type") == "key" and event.get("code") in ALT_KEYS and event.get("value") == 1:
            result.pop(index)
            index -= 1
            continue
        break
    return result


def append_cursor_move(
    events: list[dict[str, Any]], at_us: int, position: tuple[int, int],
    previous: tuple[int, int] | None,
) -> tuple[int, int]:
    x, y = round(position[0]), round(position[1])
    current = (x, y)
    if current != previous:
        events.append({"at_us": max(0, at_us), "type": "move", "x": x, "y": y})
    return current


def balance_releases(events: list[dict[str, Any]], at_us: int) -> list[dict[str, Any]]:
    keys: set[int] = set()
    buttons: set[str] = set()
    for event in events:
        if event["type"] == "key":
            if event["value"] == 1:
                keys.add(event["code"])
            elif event["value"] == 0:
                keys.discard(event["code"])
        elif event["type"] == "button":
            if event["value"] == 1:
                buttons.add(event["button"])
            else:
                buttons.discard(event["button"])
    result = list(events)
    result.extend({"at_us": at_us, "type": "key", "code": code, "value": 0} for code in sorted(keys))
    result.extend({"at_us": at_us, "type": "button", "button": button, "value": 0} for button in sorted(buttons))
    return result


def record_macro(slot: int, name: str) -> int:
    slot, name = validate_slot(slot), validate_name(name)
    with OperationLock():
        control = ControlSocket("armed", slot)
        devices: list[InputDevice] = []
        stop_requested = False
        cancelled = False

        def cancel(_number: int, _frame: Any) -> None:
            nonlocal cancelled
            cancelled = True

        previous_handlers = {number: signal.getsignal(number) for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}
        for number in previous_handlers:
            signal.signal(number, cancel)
        try:
            print("Armed · press Alt+F9 to start recording", flush=True)
            notify("Macro armed", f"{name} · press Alt+F9 to start")
            poller = select.poll()
            poller.register(control.socket.fileno(), select.POLLIN)
            while not cancelled:
                ready = poller.poll(250)
                if any(fd == control.socket.fileno() for fd, _mask in ready):
                    message = control.receive()
                    if message == "toggle":
                        break
                    if message == "abort":
                        cancelled = True
            if cancelled:
                print("Recording cancelled; previous macro kept", flush=True)
                return 130

            topology = monitor_topology()
            devices = open_input_devices()
            for device in devices:
                poller.register(device.fd, select.POLLIN | select.POLLERR | select.POLLHUP)
            started_ns = time.monotonic_ns()
            initial_cursor = cursor_position()
            events: list[dict[str, Any]] = [
                {"at_us": 0, "type": "move", "x": initial_cursor[0], "y": initial_cursor[1]},
            ]
            last_cursor = initial_cursor
            last_cursor_sample_ns = started_ns
            cursor_sample_due_ns: int | None = None
            physical_down: set[int] = set()
            suppressed_alt_releases: set[int] = set()
            control.set_status("recording", slot)
            print("Recording · press Alt+F9 to save", flush=True)
            notify("Recording started", f"{name} · press Alt+F9 to save", urgency="critical")

            while not cancelled and not stop_requested:
                timeout_ms = 100
                if cursor_sample_due_ns is not None:
                    remaining_ns = max(0, cursor_sample_due_ns - time.monotonic_ns())
                    timeout_ms = min(timeout_ms, (remaining_ns + 999_999) // 1_000_000)
                for fd, mask in poller.poll(timeout_ms):
                    now_ns = time.monotonic_ns()
                    if fd == control.socket.fileno():
                        message = control.receive()
                        if message == "toggle":
                            stop_requested = True
                        elif message == "abort":
                            cancelled = True
                        continue
                    device = next((item for item in devices if item.fd == fd), None)
                    if device is None:
                        continue
                    if mask & (select.POLLERR | select.POLLHUP):
                        raise MacroError(f"input device became unavailable: {device.name}")
                    for kind, code, value in read_device_events(device):
                        now_ns = time.monotonic_ns()
                        cursor_motion = (
                            (kind == EV_REL and code in (REL_X, REL_Y))
                            or (device.touch is not None and kind == EV_ABS and code in (ABS_MT_POSITION_X, ABS_MT_POSITION_Y))
                        )
                        if cursor_motion:
                            due_ns = max(last_cursor_sample_ns + CURSOR_SAMPLE_INTERVAL_NS, now_ns)
                            if cursor_sample_due_ns is None or due_ns < cursor_sample_due_ns:
                                cursor_sample_due_ns = due_ns
                        if device.touch is not None and kind == EV_ABS:
                            action = device.touch.feed(code, value, now_ns)
                            if action:
                                events.append({"at_us": relative_us(started_ns, now_ns), "type": "action", "action": action})
                        if kind != EV_KEY:
                            continue
                        if code in POINTER_BUTTONS:
                            button = POINTER_BUTTONS[code]
                            if value == 1:
                                x, y = cursor_position()
                                event_at_us = relative_us(started_ns, now_ns)
                                last_cursor = append_cursor_move(events, event_at_us, (x, y), last_cursor)
                                last_cursor_sample_ns = now_ns
                                cursor_sample_due_ns = None
                                physical_down.add(code)
                                events.append({"at_us": event_at_us, "type": "button", "button": button, "value": 1, "x": x, "y": y})
                            elif value == 0 and code in physical_down:
                                physical_down.discard(code)
                                events.append({"at_us": relative_us(started_ns, now_ns), "type": "button", "button": button, "value": 0})
                            continue
                        if device.touch is not None:
                            # BTN_TOUCH/BTN_TOOL_* describe contacts. Hyprland
                            # turns their ABS movement into pointer motion; they
                            # are not keyboard keys or standalone clicks.
                            continue
                        if not 0 <= code <= KEY_MAX or value not in (0, 1, 2):
                            continue
                        alt_held = bool(physical_down.intersection(ALT_KEYS))
                        reserved = alt_held and (code == KEY_F9 or code in MACRO_NUMBER_KEYS)
                        if value == 1:
                            physical_down.add(code)
                        elif value == 0:
                            if code not in physical_down:
                                continue
                            physical_down.discard(code)
                        elif code not in physical_down:
                            continue
                        if reserved and value == 1 and events:
                            trailing_index = len(events) - 1
                            while trailing_index >= 0 and events[trailing_index].get("type") == "move":
                                trailing_index -= 1
                            if trailing_index >= 0:
                                trailing = events[trailing_index]
                                if trailing.get("type") == "key" and trailing.get("code") in ALT_KEYS and trailing.get("value") == 1:
                                    suppressed_alt_releases.add(int(trailing["code"]))
                                    events.pop(trailing_index)
                        if code in suppressed_alt_releases and value == 0:
                            suppressed_alt_releases.discard(code)
                            continue
                        if reserved or (code in ALT_KEYS and value == 0 and KEY_F9 in physical_down):
                            continue
                        events.append({"at_us": relative_us(started_ns, now_ns), "type": "key", "code": code, "value": value})

                sample_ns = time.monotonic_ns()
                if cursor_sample_due_ns is not None and sample_ns >= cursor_sample_due_ns:
                    last_cursor = append_cursor_move(
                        events, relative_us(started_ns, sample_ns), cursor_position(), last_cursor,
                    )
                    last_cursor_sample_ns = sample_ns
                    cursor_sample_due_ns = None

            if cancelled:
                print("Recording cancelled; previous macro kept", flush=True)
                notify("Recording cancelled", "Previous macro was kept")
                return 130
            duration_us = relative_us(started_ns)
            if cursor_sample_due_ns is not None:
                last_cursor = append_cursor_move(events, duration_us, cursor_position(), last_cursor)
            events = balance_releases(trim_control_tail(events), duration_us)
            macro = {
                "version": SCHEMA_VERSION, "slot": slot, "name": name,
                "created_at": utc_now(), "updated_at": utc_now(),
                "duration_us": duration_us, "monitor_topology": topology, "events": events,
            }
            validate_macro(macro)
            save_macro(macro)
            print(f"Saved · Macro {slot} · {len(events)} events · {duration_us / 1_000_000:.2f}s", flush=True)
            notify("Macro saved", f"Macro {slot} · {name}")
            return 0
        finally:
            for device in devices:
                try:
                    os.close(device.fd)
                except OSError:
                    pass
            control.close()
            for number, handler in previous_handlers.items():
                signal.signal(number, handler)


def _uinput_descriptor(name: str) -> bytes:
    encoded = name.encode()[:79] + b"\0"
    encoded = encoded.ljust(80, b"\0")
    return struct.pack("80sHHHHi" + "i" * 256, encoded, *INPUT_ID, 0, *([0] * 256))


class VirtualInput:
    def __init__(self) -> None:
        path = os.environ.get("YESKO_MACRO_UINPUT", "/dev/uinput")
        try:
            self.keyboard = os.open(path, os.O_WRONLY | os.O_NONBLOCK | os.O_CLOEXEC)
            self.pointer = os.open(path, os.O_WRONLY | os.O_NONBLOCK | os.O_CLOEXEC)
        except OSError as error:
            raise MacroError(f"uinput is unavailable: {error}") from error
        try:
            fcntl.ioctl(self.keyboard, UI_SET_EVBIT, EV_KEY)
            for code in range(KEY_MAX + 1):
                fcntl.ioctl(self.keyboard, UI_SET_KEYBIT, code)
            os.write(self.keyboard, _uinput_descriptor("YESKO Macro Keyboard"))
            fcntl.ioctl(self.keyboard, UI_DEV_CREATE)

            fcntl.ioctl(self.pointer, UI_SET_EVBIT, EV_KEY)
            fcntl.ioctl(self.pointer, UI_SET_EVBIT, EV_REL)
            fcntl.ioctl(self.pointer, UI_SET_RELBIT, REL_X)
            fcntl.ioctl(self.pointer, UI_SET_RELBIT, REL_Y)
            for code in POINTER_BUTTONS:
                fcntl.ioctl(self.pointer, UI_SET_KEYBIT, code)
            os.write(self.pointer, _uinput_descriptor("YESKO Macro Pointer"))
            fcntl.ioctl(self.pointer, UI_DEV_CREATE)
        except Exception:
            self.close()
            raise
        time.sleep(0.12)
        self.down_keys: set[int] = set()
        self.down_buttons: set[int] = set()

    @staticmethod
    def _emit(fd: int, kind: int, code: int, value: int) -> None:
        now = time.time()
        seconds = int(now)
        microseconds = int((now - seconds) * 1_000_000)
        os.write(fd, INPUT_EVENT.pack(seconds, microseconds, kind, code, value))
        os.write(fd, INPUT_EVENT.pack(seconds, microseconds, EV_SYN, SYN_REPORT, 0))

    def key(self, code: int, value: int) -> None:
        self._emit(self.keyboard, EV_KEY, code, value)
        if value == 1:
            self.down_keys.add(code)
        elif value == 0:
            self.down_keys.discard(code)

    def button(self, name: str, value: int) -> None:
        code = {value: key for key, value in POINTER_BUTTONS.items()}[name]
        self._emit(self.pointer, EV_KEY, code, value)
        if value == 1:
            self.down_buttons.add(code)
        else:
            self.down_buttons.discard(code)

    def release_all(self) -> None:
        for code in sorted(self.down_keys):
            self._emit(self.keyboard, EV_KEY, code, 0)
        for code in sorted(self.down_buttons):
            self._emit(self.pointer, EV_KEY, code, 0)
        self.down_keys.clear()
        self.down_buttons.clear()

    def close(self) -> None:
        for attribute in ("keyboard", "pointer"):
            fd = getattr(self, attribute, None)
            if fd is None:
                continue
            try:
                fcntl.ioctl(fd, UI_DEV_DESTROY)
            except OSError:
                pass
            try:
                os.close(fd)
            except OSError:
                pass
            setattr(self, attribute, None)


def run_semantic_action(action: str) -> None:
    if action == "workspace_previous":
        hypr_workspace_focus("e-1")
    elif action == "workspace_next":
        hypr_workspace_focus("e+1")
    else:
        commands = {
            "special_previous": ["caelestia", "shell", "hypr", "cycleSpecialWorkspace", "previous"],
            "special_toggle": ["caelestia", "toggle", "specialws"],
            "lock_session": ["loginctl", "lock-session"],
            "screen_to_text": [str(Path.home() / ".local/bin/screen-to-text")],
        }
        command = commands.get(action)
        if not command:
            raise MacroError(f"unknown semantic action: {action}")
        try:
            subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError as error:
            raise MacroError(f"semantic action could not start: {error}") from error


def _wait_until(target_ns: int, control: ControlSocket) -> None:
    poller = select.poll()
    poller.register(control.socket.fileno(), select.POLLIN)
    while True:
        remaining_ns = target_ns - time.monotonic_ns()
        if remaining_ns <= 0:
            return
        timeout_ms = max(1, min(100, (remaining_ns + 999_999) // 1_000_000))
        if poller.poll(timeout_ms):
            if control.receive() in {"toggle", "abort"}:
                raise PlaybackAborted


def play_macro(slot: int) -> int:
    slot = validate_slot(slot)
    with OperationLock():
        macro = load_macro(slot)
        if not isinstance(macro, dict):
            notify("Macro not recorded", f"Macro {slot} is empty")
            return 4
        validate_macro(macro)
        current_topology = monitor_topology()
        if current_topology != macro.get("monitor_topology"):
            notify("Macro stopped", "Monitor layout or scale changed", urgency="critical")
            raise MacroError("monitor layout or scale differs from the recording")
        control = ControlSocket("playing", slot)
        virtual: VirtualInput | None = None
        try:
            virtual = VirtualInput()
            focus_tracker = CursorFocusTracker()
            cursor_anchor_seen = False
            started_ns = time.monotonic_ns()
            notify("Macro playing", f"Macro {slot} · {macro['name']}")
            for event in macro["events"]:
                _wait_until(started_ns + event["at_us"] * 1000, control)
                if event["type"] == "key":
                    if event["code"] in TOUCH_STATE_KEYS:
                        continue
                    virtual.key(event["code"], event["value"])
                elif event["type"] == "move":
                    hypr_cursor_move(event["x"], event["y"])
                    if cursor_anchor_seen:
                        focus_tracker.follow(event["x"], event["y"])
                    else:
                        cursor_anchor_seen = True
                elif event["type"] == "button":
                    if event["value"] == 1:
                        hypr_cursor_move(event["x"], event["y"])
                    virtual.button(event["button"], event["value"])
                else:
                    run_semantic_action(event["action"])
            virtual.release_all()
            return 0
        except PlaybackAborted:
            notify("Macro stopped", f"Macro {slot} playback aborted")
            return 130
        finally:
            if virtual is not None:
                virtual.release_all()
                virtual.close()
            control.close()


def runtime_status() -> dict[str, Any]:
    path = runtime_dir() / "status.json"
    try:
        status = json.loads(path.read_text(encoding="utf-8"))
        pid = int(status.get("pid", 0))
        os.kill(pid, 0)
        return status
    except (OSError, ValueError, TypeError, json.JSONDecodeError):
        return {"state": "idle", "pid": None, "slot": None}


def status_payload() -> dict[str, Any]:
    index = load_index()
    slots = []
    for slot in SLOTS:
        item = index["slots"].get(str(slot))
        numpad = index["hotkeys"].get(str(slot), "")
        slots.append({
            "slot": slot, "numpad": numpad,
            "shortcut": f"Alt+Num{numpad}" if numpad else "No shortcut",
            "saved": isinstance(item, dict),
            "name": item.get("name", f"Macro {slot}") if isinstance(item, dict) else f"Macro {slot}",
            "event_count": item.get("event_count", 0) if isinstance(item, dict) else 0,
            "duration_us": item.get("duration_us", 0) if isinstance(item, dict) else 0,
            "compressed_bytes": item.get("compressed_bytes", 0) if isinstance(item, dict) else 0,
            "updated_at": item.get("updated_at") if isinstance(item, dict) else None,
        })
    active = runtime_status()
    return {
        "ok": True, "module": "macros", "action": "status", "state": "ready",
        "health": "pass", "enabled": True, "slots": slots, "active": active,
        "storage": {
            "version": SCHEMA_VERSION,
            "event_format": EVENT_FORMAT,
            "compressed_bytes": sum(item["compressed_bytes"] for item in slots),
        },
        "updated_at": utc_now(),
    }


def rename_macro(slot: int, name: str) -> dict[str, Any]:
    slot, name = validate_slot(slot), validate_name(name)
    with OperationLock():
        index = load_index()
        item = index["slots"].get(str(slot))
        if not isinstance(item, dict):
            raise MacroError(f"Macro {slot} has no saved recording")
        item["name"] = name
        item["updated_at"] = utc_now()
        validate_index(index)
        atomic_json(index_path(), index)
    return {"ok": True, "module": "macros", "action": "rename", "state": "success", "slot": slot, "name": name}


def configure_macro(slot: int, name: str, numpad: str) -> dict[str, Any]:
    slot, name = validate_slot(slot), validate_name(name)
    if numpad != "none" and re.fullmatch(r"[0-9]", numpad) is None:
        raise MacroError("numpad shortcut must be none or a digit from 0 to 9")
    with OperationLock():
        index = load_index()
        for other_slot, assigned in index["hotkeys"].items():
            if other_slot != str(slot) and assigned == numpad:
                raise MacroError(f"Alt+Num{numpad} is already assigned to Macro {other_slot}")
        item = index["slots"].get(str(slot))
        if isinstance(item, dict):
            item["name"] = name
            item["updated_at"] = utc_now()
        if numpad == "none":
            index["hotkeys"].pop(str(slot), None)
        else:
            index["hotkeys"][str(slot)] = numpad
        validate_index(index)
        atomic_json(index_path(), index)
    return {
        "ok": True, "module": "macros", "action": "configure", "state": "success",
        "slot": slot, "name": name, "numpad": "" if numpad == "none" else numpad,
        "shortcut": "No shortcut" if numpad == "none" else f"Alt+Num{numpad}",
    }


def play_hotkey(numpad: str) -> int:
    if re.fullmatch(r"[0-9]", numpad) is None:
        raise MacroError("numpad shortcut must be a digit from 0 to 9")
    index = load_index()
    slot = next((int(key) for key, value in index["hotkeys"].items() if value == numpad), None)
    if slot is None or str(slot) not in index["slots"]:
        return 0
    return play_macro(slot)


def delete_macro(slot: int) -> dict[str, Any]:
    slot = validate_slot(slot)
    with OperationLock():
        index = load_index()
        existed = index["slots"].pop(str(slot), None) is not None
        shortcut_existed = index["hotkeys"].pop(str(slot), None) is not None
        if existed or shortcut_existed:
            validate_index(index)
            atomic_json(index_path(), index)
            _cleanup_artifacts(index)
    return {"ok": True, "module": "macros", "action": "delete", "state": "success", "slot": slot, "deleted": existed}


def parser() -> argparse.ArgumentParser:
    root = argparse.ArgumentParser(prog="yesko-macro")
    commands = root.add_subparsers(dest="command", required=True)
    for name in ("record", "arm"):
        command = commands.add_parser(name)
        command.add_argument("--slot", required=True, type=int)
        command.add_argument("--name", required=True)
    play = commands.add_parser("play")
    play.add_argument("--slot", required=True, type=int)
    play_hotkey_command = commands.add_parser("play-hotkey")
    play_hotkey_command.add_argument("--numpad", required=True)
    rename = commands.add_parser("rename")
    rename.add_argument("--slot", required=True, type=int)
    rename.add_argument("--name", required=True)
    configure = commands.add_parser("configure")
    configure.add_argument("--slot", required=True, type=int)
    configure.add_argument("--name", required=True)
    configure.add_argument("--numpad", required=True)
    delete = commands.add_parser("delete")
    delete.add_argument("--slot", required=True, type=int)
    commands.add_parser("toggle")
    commands.add_parser("abort")
    status = commands.add_parser("status")
    status.add_argument("--json", action="store_true")
    commands.add_parser("self-test")
    return root


def self_test() -> None:
    detector = TouchGestureDetector(0, 1000, 0, 1000)
    now = 1_000_000_000
    for slot in range(4):
        detector.feed(ABS_MT_SLOT, slot, now)
        detector.feed(ABS_MT_TRACKING_ID, slot + 1, now)
        detector.feed(ABS_MT_POSITION_X, 500, now)
        detector.feed(ABS_MT_POSITION_Y, 500, now)
    action = None
    for slot in range(4):
        detector.feed(ABS_MT_SLOT, slot, now + 150_000_000)
        action = detector.feed(ABS_MT_TRACKING_ID, -1, now + 150_000_000) or action
    if action is not None:
        raise MacroError("four-finger tap must be recorded from the configured shortcut")
    print("PASS: YESKO macro recorder self-test")


def main(argv: list[str] | None = None) -> int:
    args = parser().parse_args(argv)
    try:
        if args.command in {"record", "arm"}:
            return record_macro(args.slot, args.name)
        if args.command == "play":
            return play_macro(args.slot)
        if args.command == "play-hotkey":
            return play_hotkey(args.numpad)
        if args.command == "toggle":
            return 0 if send_control("toggle") else 3
        if args.command == "abort":
            return 0 if send_control("abort") else 3
        if args.command == "status":
            print(json.dumps(status_payload(), ensure_ascii=False, separators=(",", ":")))
            return 0
        if args.command == "rename":
            print(json.dumps(rename_macro(args.slot, args.name), ensure_ascii=False, separators=(",", ":")))
            return 0
        if args.command == "configure":
            print(json.dumps(configure_macro(args.slot, args.name, args.numpad), ensure_ascii=False, separators=(",", ":")))
            return 0
        if args.command == "delete":
            print(json.dumps(delete_macro(args.slot), ensure_ascii=False, separators=(",", ":")))
            return 0
        self_test()
        return 0
    except MacroError as error:
        notify("Macro error", str(error), urgency="critical")
        print(f"yesko-macro: {error}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
