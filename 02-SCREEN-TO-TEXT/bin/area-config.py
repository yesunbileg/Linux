#!/usr/bin/env python3
"""Own the single persisted Screen-to-Text capture area."""

from __future__ import annotations

import argparse
import json
import os
import re
import tempfile
from datetime import datetime, timezone
from pathlib import Path
from typing import Any


VERSION = 1
COORDINATE_LIMIT = 32768
SIZE_LIMIT = 32768


class AreaError(ValueError):
    pass


def area_path() -> Path:
    configured = os.environ.get("SCREEN_TO_TEXT_AREA_FILE", "").strip()
    if configured:
        return Path(configured).expanduser()
    return Path(__file__).resolve().parents[1] / "config" / "capture-area.json"


def backup_path(path: Path) -> Path:
    return path.with_name("capture-area.backup.json")


def default_area() -> dict[str, Any]:
    return {
        "version": VERSION,
        "configured": False,
        "x": 0,
        "y": 0,
        "width": 0,
        "height": 0,
        "updated_at": None,
    }


def _plain_integer(value: Any, name: str) -> int:
    if isinstance(value, bool) or not isinstance(value, int):
        raise AreaError(f"{name} must be an integer")
    return value


def validate(payload: Any) -> dict[str, Any]:
    if not isinstance(payload, dict) or payload.get("version") != VERSION:
        raise AreaError("unsupported or invalid capture-area data")
    if not isinstance(payload.get("configured"), bool):
        raise AreaError("configured must be true or false")

    result = default_area()
    result["configured"] = payload["configured"]
    result["x"] = _plain_integer(payload.get("x"), "x")
    result["y"] = _plain_integer(payload.get("y"), "y")
    result["width"] = _plain_integer(payload.get("width"), "width")
    result["height"] = _plain_integer(payload.get("height"), "height")
    updated_at = payload.get("updated_at")
    if updated_at is not None and not isinstance(updated_at, str):
        raise AreaError("updated_at must be text or null")
    result["updated_at"] = updated_at

    if abs(result["x"]) > COORDINATE_LIMIT or abs(result["y"]) > COORDINATE_LIMIT:
        raise AreaError(f"x and y must be between -{COORDINATE_LIMIT} and {COORDINATE_LIMIT}")
    if result["configured"]:
        if not 1 <= result["width"] <= SIZE_LIMIT or not 1 <= result["height"] <= SIZE_LIMIT:
            raise AreaError(f"width and height must be between 1 and {SIZE_LIMIT}")
    elif result["width"] != 0 or result["height"] != 0:
        raise AreaError("an unconfigured area must have zero width and height")
    return result


def load(path: Path) -> dict[str, Any]:
    if not path.exists():
        return default_area()
    try:
        return validate(json.loads(path.read_text(encoding="utf-8")))
    except (OSError, json.JSONDecodeError, AreaError) as error:
        raise AreaError(f"capture area could not be read: {error}") from error


def atomic_json(path: Path, payload: dict[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temporary = Path(temporary_name)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        temporary.chmod(path.stat().st_mode & 0o777 if path.exists() else 0o644)
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def save(path: Path, x: int, y: int, width: int, height: int) -> dict[str, Any]:
    current = load(path)
    payload = validate({
        "version": VERSION,
        "configured": True,
        "x": x,
        "y": y,
        "width": width,
        "height": height,
        "updated_at": datetime.now(timezone.utc).isoformat(timespec="seconds"),
    })
    atomic_json(backup_path(path), current)
    atomic_json(path, payload)
    return payload


def parse_geometry(raw: str) -> tuple[int, int, int, int]:
    match = re.fullmatch(r"\s*(-?\d+),(-?\d+)\s+(\d+)x(\d+)\s*", raw)
    if match is None:
        raise AreaError("selected area has an invalid geometry")
    return tuple(int(value) for value in match.groups())


def _self_test() -> None:
    with tempfile.TemporaryDirectory(prefix="screen-to-text-area-") as directory:
        path = Path(directory) / "capture-area.json"
        assert load(path)["configured"] is False
        first = save(path, -20, 30, 640, 240)
        assert first["x"] == -20 and first["width"] == 640
        assert load(path) == first
        assert load(backup_path(path))["configured"] is False
        second = save(path, 10, 12, 800, 300)
        assert load(backup_path(path)) == first
        assert load(path) == second
        assert parse_geometry("-10,20 640x240\n") == (-10, 20, 640, 240)


def main() -> int:
    parser = argparse.ArgumentParser(description="Read or save the single Screen-to-Text capture area.")
    subparsers = parser.add_subparsers(dest="command", required=True)
    subparsers.add_parser("status")
    subparsers.add_parser("geometry")
    save_parser = subparsers.add_parser("save")
    save_parser.add_argument("x", type=int)
    save_parser.add_argument("y", type=int)
    save_parser.add_argument("width", type=int)
    save_parser.add_argument("height", type=int)
    geometry_parser = subparsers.add_parser("save-geometry")
    geometry_parser.add_argument("geometry")
    subparsers.add_parser("self-test")
    args = parser.parse_args()

    try:
        path = area_path()
        if args.command == "self-test":
            _self_test()
            print("PASS: saved OCR area storage")
            return 0
        if args.command == "save":
            payload = save(path, args.x, args.y, args.width, args.height)
        elif args.command == "save-geometry":
            payload = save(path, *parse_geometry(args.geometry))
        else:
            payload = load(path)
        if args.command == "geometry":
            if not payload["configured"]:
                print("saved OCR area is not configured", file=os.sys.stderr)
                return 3
            print(f'{payload["x"]},{payload["y"]} {payload["width"]}x{payload["height"]}')
        else:
            print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))
        return 0
    except (AreaError, OSError) as error:
        print(f"area-config: {error}", file=os.sys.stderr)
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
