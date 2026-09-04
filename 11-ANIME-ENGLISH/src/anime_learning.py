#!/usr/bin/env python3

from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import tempfile
from datetime import datetime
from pathlib import Path
from typing import Any


TIMESTAMP_RE = re.compile(
    r"^(?P<h>\d{2}):(?P<m>\d{2}):(?P<s>\d{2})[,.](?P<ms>\d{3})$"
)


class AnimeLearningError(ValueError):
    pass


def timestamp_seconds(value: str) -> float:
    match = TIMESTAMP_RE.fullmatch(value.strip())
    if not match:
        raise AnimeLearningError(f"Invalid SRT timestamp: {value!r}")

    hours = int(match["h"])
    minutes = int(match["m"])
    seconds = int(match["s"])
    millis = int(match["ms"])

    if minutes > 59 or seconds > 59:
        raise AnimeLearningError(f"Invalid SRT timestamp: {value!r}")

    return hours * 3600 + minutes * 60 + seconds + millis / 1000.0


def parse_srt(text: str) -> list[dict[str, Any]]:
    normalized = text.replace("\r\n", "\n").replace("\r", "\n").strip()
    if not normalized:
        return []

    cues: list[dict[str, Any]] = []

    for block in re.split(r"\n{2,}", normalized):
        lines = block.splitlines()
        if len(lines) < 3:
            raise AnimeLearningError(f"Invalid SRT block: {block!r}")

        try:
            index = int(lines[0].strip())
        except ValueError as exc:
            raise AnimeLearningError(
                f"Invalid subtitle index: {lines[0]!r}"
            ) from exc

        timeline = lines[1].split("-->")
        if len(timeline) != 2:
            raise AnimeLearningError(
                f"Invalid subtitle timeline: {lines[1]!r}"
            )

        start = timestamp_seconds(timeline[0].strip())
        end = timestamp_seconds(timeline[1].strip())

        if end < start:
            raise AnimeLearningError(
                f"Subtitle {index} ends before it starts"
            )

        english = "\n".join(lines[2:]).strip()

        cues.append(
            {
                "index": index,
                "start": start,
                "end": end,
                "english": english,
            }
        )

    return cues


def validate_learning_data(data: dict[str, Any]) -> None:
    if data.get("schema") != 1:
        raise AnimeLearningError("Unsupported learning-data schema")

    cues = data.get("cues")
    if not isinstance(cues, list):
        raise AnimeLearningError("'cues' must be a list")

    previous_start = -1.0

    for number, cue in enumerate(cues, start=1):
        if not isinstance(cue, dict):
            raise AnimeLearningError(f"Cue {number} must be an object")

        required = ("index", "start", "end", "english", "mongolian")
        missing = [key for key in required if key not in cue]
        if missing:
            raise AnimeLearningError(
                f"Cue {number} missing: {', '.join(missing)}"
            )

        try:
            start = float(cue["start"])
            end = float(cue["end"])
        except (TypeError, ValueError) as exc:
            raise AnimeLearningError(
                f"Cue {number} has invalid timeline"
            ) from exc

        if start < 0 or end < start:
            raise AnimeLearningError(
                f"Cue {number} has invalid timeline"
            )

        if start < previous_start:
            raise AnimeLearningError(
                "Cues must be ordered by start time"
            )

        previous_start = start

        if not isinstance(cue["english"], str):
            raise AnimeLearningError(
                f"Cue {number} english must be text"
            )

        if not isinstance(cue["mongolian"], str):
            raise AnimeLearningError(
                f"Cue {number} mongolian must be text"
            )

        vocabulary = cue.get("vocabulary", [])
        grammar = cue.get("grammar", [])

        if not isinstance(vocabulary, list):
            raise AnimeLearningError(
                f"Cue {number} vocabulary must be a list"
            )

        if not isinstance(grammar, list):
            raise AnimeLearningError(
                f"Cue {number} grammar must be a list"
            )


def load_learning_file(path: Path) -> dict[str, Any]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as exc:
        raise AnimeLearningError(str(exc)) from exc

    if not isinstance(data, dict):
        raise AnimeLearningError("Learning file root must be an object")

    validate_learning_data(data)
    return data


def cue_at(cues: list[dict[str, Any]], position: float) -> dict[str, Any] | None:
    lo = 0
    hi = len(cues) - 1

    while lo <= hi:
        mid = (lo + hi) // 2
        cue = cues[mid]

        start = float(cue["start"])
        end = float(cue["end"])

        if position < start:
            hi = mid - 1
        elif position > end:
            lo = mid + 1
        else:
            return cue

    return None



STAR_FILE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}\.json$")


def starred_root() -> Path:
    override = os.environ.get("YESKO_ANIME_STARRED_DIR")
    if override:
        return Path(override).expanduser()
    return Path(__file__).resolve().parents[1] / "data" / "starred"


def normalise_learning_file(learning_file: str) -> str:
    return os.path.abspath(os.path.expanduser(learning_file))


def cue_key(learning_file: str, cue: dict[str, Any]) -> str:
    try:
        index = int(cue["index"])
        start = float(cue["start"])
        end = float(cue["end"])
    except (KeyError, TypeError, ValueError) as exc:
        raise AnimeLearningError("Starred cue has invalid identity fields") from exc

    english = cue.get("english")
    if not isinstance(english, str):
        raise AnimeLearningError("Starred cue english must be text")

    return "\x1f".join(
        (
            normalise_learning_file(learning_file),
            str(index),
            f"{start:.6f}",
            f"{end:.6f}",
            english,
        )
    )


def cue_item_id(learning_file: str, cue: dict[str, Any]) -> str:
    return hashlib.sha256(
        cue_key(learning_file, cue).encode("utf-8")
    ).hexdigest()[:24]


def _backup_path(path: Path) -> Path:
    return path.with_name(path.stem + ".backup" + path.suffix)


def _atomic_write_bytes(path: Path, payload: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary_name = tempfile.mkstemp(
        prefix=f".{path.name}.",
        suffix=".tmp",
        dir=path.parent,
    )
    temporary = Path(temporary_name)
    try:
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(payload)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def _atomic_write_json(path: Path, payload: dict[str, Any]) -> None:
    if path.exists():
        _atomic_write_bytes(_backup_path(path), path.read_bytes())

    encoded = (
        json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
    ).encode("utf-8")
    _atomic_write_bytes(path, encoded)


def _valid_daily_payload(data: Any, date_value: str) -> bool:
    return (
        isinstance(data, dict)
        and data.get("schema") == 1
        and data.get("date") == date_value
        and isinstance(data.get("items"), list)
        and all(isinstance(item, dict) for item in data["items"])
    )


def _load_daily(path: Path, date_value: str) -> dict[str, Any]:
    if not path.exists():
        return {"schema": 1, "date": date_value, "items": []}

    candidates = (path, _backup_path(path))
    for candidate in candidates:
        if not candidate.exists():
            continue
        try:
            data = json.loads(candidate.read_text(encoding="utf-8"))
        except (OSError, json.JSONDecodeError):
            continue
        if not _valid_daily_payload(data, date_value):
            continue
        if candidate != path:
            _atomic_write_bytes(path, candidate.read_bytes())
        return data

    raise AnimeLearningError(f"Starred file is invalid: {path}")


def _daily_files(root: Path) -> list[Path]:
    if not root.exists():
        return []
    return sorted(
        path
        for path in root.iterdir()
        if path.is_file() and STAR_FILE_RE.fullmatch(path.name)
    )


def _normalise_star_cue(cue: dict[str, Any]) -> dict[str, Any]:
    required = ("index", "start", "end", "english", "mongolian")
    missing = [name for name in required if name not in cue]
    if missing:
        raise AnimeLearningError(
            "Starred cue missing: " + ", ".join(missing)
        )

    try:
        index = int(cue["index"])
        start = float(cue["start"])
        end = float(cue["end"])
    except (TypeError, ValueError) as exc:
        raise AnimeLearningError("Starred cue has invalid timeline") from exc

    if start < 0 or end < start:
        raise AnimeLearningError("Starred cue has invalid timeline")

    english = cue["english"]
    mongolian = cue["mongolian"]
    vocabulary = cue.get("vocabulary", [])
    grammar = cue.get("grammar", [])

    if not isinstance(english, str) or not isinstance(mongolian, str):
        raise AnimeLearningError("Starred cue text fields must be text")
    if not isinstance(vocabulary, list) or not isinstance(grammar, list):
        raise AnimeLearningError(
            "Starred vocabulary and grammar must be lists"
        )

    return {
        "index": index,
        "start": start,
        "end": end,
        "english": english,
        "mongolian": mongolian,
        "vocabulary": vocabulary,
        "grammar": grammar,
    }


def _rebuild_star_index(root: Path) -> dict[str, Any]:
    by_key: dict[str, dict[str, str]] = {}

    for path in _daily_files(root):
        date_value = path.stem
        data = _load_daily(path, date_value)

        for item in data["items"]:
            key = item.get("cue_key")
            item_id = item.get("id")
            if isinstance(key, str) and isinstance(item_id, str):
                by_key[key] = {
                    "id": item_id,
                    "date": date_value,
                }

    payload = {
        "schema": 1,
        "by_key": by_key,
    }
    _atomic_write_json(root / "index.json", payload)
    return payload


def set_starred(
    learning_file: str,
    cue: dict[str, Any],
    starred: bool,
    *,
    now: datetime | None = None,
) -> dict[str, Any]:
    normalised = _normalise_star_cue(cue)
    source = normalise_learning_file(learning_file)
    key = cue_key(source, normalised)
    item_id = cue_item_id(source, normalised)
    root = starred_root()
    root.mkdir(parents=True, exist_ok=True)

    changed_dates: set[str] = set()

    # Remove this logical cue from every date first. This makes star=true
    # idempotent and repairs any accidental historical duplicate.
    for path in _daily_files(root):
        date_value = path.stem
        data = _load_daily(path, date_value)
        kept = [
            item
            for item in data["items"]
            if item.get("cue_key") != key
        ]
        if len(kept) != len(data["items"]):
            data["items"] = kept
            _atomic_write_json(path, data)
            changed_dates.add(date_value)

    target_date: str | None = None

    if starred:
        current = now or datetime.now().astimezone()
        target_date = current.date().isoformat()
        path = root / f"{target_date}.json"
        data = _load_daily(path, target_date)

        item = {
            "id": item_id,
            "cue_key": key,
            "saved_at": current.astimezone().isoformat(timespec="seconds"),
            "learning_file": source,
            "cue_index": normalised["index"],
            "start": normalised["start"],
            "end": normalised["end"],
            "english": normalised["english"],
            "mongolian": normalised["mongolian"],
            "vocabulary": normalised["vocabulary"],
            "grammar": normalised["grammar"],
        }

        data["items"].append(item)
        _atomic_write_json(path, data)
        changed_dates.add(target_date)

    index = _rebuild_star_index(root)

    return {
        "ok": True,
        "starred": starred,
        "item_id": item_id,
        "cue_key": key,
        "date": target_date,
        "changed_dates": sorted(changed_dates),
        "index_file": str(root / "index.json"),
        "daily_file": (
            str(root / f"{target_date}.json")
            if target_date is not None
            else None
        ),
        "starred_total": len(index["by_key"]),
    }


def command_star_set(args: argparse.Namespace) -> int:
    try:
        cue = json.loads(args.cue_json)
    except json.JSONDecodeError as exc:
        raise AnimeLearningError("cue-json must be valid JSON") from exc

    if not isinstance(cue, dict):
        raise AnimeLearningError("cue-json must contain one cue object")

    result = set_starred(
        args.learning_file,
        cue,
        args.starred == "true",
    )
    print(json.dumps(result, ensure_ascii=False))
    return 0


def command_validate(args: argparse.Namespace) -> int:
    data = load_learning_file(Path(args.file))
    print(
        json.dumps(
            {
                "ok": True,
                "schema": data["schema"],
                "title": data.get("title", ""),
                "cue_count": len(data["cues"]),
            },
            ensure_ascii=False,
        )
    )
    return 0


def command_match(args: argparse.Namespace) -> int:
    data = load_learning_file(Path(args.file))
    cue = cue_at(data["cues"], args.position)

    print(
        json.dumps(
            {
                "ok": True,
                "position": args.position,
                "cue": cue,
            },
            ensure_ascii=False,
        )
    )
    return 0


def command_parse_srt(args: argparse.Namespace) -> int:
    path = Path(args.file)
    cues = parse_srt(path.read_text(encoding="utf-8-sig"))

    print(
        json.dumps(
            {
                "schema": 1,
                "title": path.stem,
                "source": str(path),
                "cues": [
                    {
                        **cue,
                        "mongolian": "",
                        "vocabulary": [],
                        "grammar": [],
                    }
                    for cue in cues
                ],
            },
            ensure_ascii=False,
            indent=2,
        )
    )
    return 0


def parser() -> argparse.ArgumentParser:
    root = argparse.ArgumentParser(prog="anime-learning")
    sub = root.add_subparsers(dest="command", required=True)

    validate = sub.add_parser("validate")
    validate.add_argument("file")
    validate.set_defaults(func=command_validate)

    match = sub.add_parser("match")
    match.add_argument("file")
    match.add_argument("position", type=float)
    match.set_defaults(func=command_match)

    parse = sub.add_parser("parse-srt")
    parse.add_argument("file")
    parse.set_defaults(func=command_parse_srt)

    star = sub.add_parser("star-set")
    star.add_argument("--learning-file", required=True)
    star.add_argument("--cue-json", required=True)
    star.add_argument(
        "--starred",
        required=True,
        choices=("true", "false"),
    )
    star.set_defaults(func=command_star_set)

    return root


def main() -> int:
    args = parser().parse_args()

    try:
        return args.func(args)
    except AnimeLearningError as exc:
        print(
            json.dumps(
                {"ok": False, "error": str(exc)},
                ensure_ascii=False,
            )
        )
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
