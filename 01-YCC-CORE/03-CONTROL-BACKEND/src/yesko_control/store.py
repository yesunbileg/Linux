"""Locked, revision-checked writes for user-owned UI metadata."""
from __future__ import annotations

import json
from pathlib import Path
from typing import Mapping, Any

from .config import project_root
from .errors import ControlError
from .process import atomic_write_text, resource_lock

DATASETS = {
    "features": ("other-features.json", "features", {"title", "summary", "folder", "details"}),
    "scripts": ("browser-scripts.json", "scripts", {"title", "trigger", "summary", "details"}),
    "notes": ("hotkey-notes.json", "notes", {"shortcut", "note"}),
}


def save(action: str, params: Mapping[str, str]) -> dict[str, Any]:
    dataset = params.get("dataset", "")
    if dataset not in DATASETS or action not in {"save", "delete"}:
        raise ControlError("unsupported metadata action")
    filename, collection, fields = DATASETS[dataset]
    path = project_root() / "data" / filename
    with resource_lock("desktop-integration"), resource_lock("metadata-" + dataset):
        if path.is_symlink():
            raise ControlError("metadata must be a regular managed file")
        raw = path.read_text(encoding="utf-8") if path.exists() else ""
        if params.get("expected", "") != raw:
            raise ControlError("Saved data changed. Reopen this editor before saving; your draft has been retained.")
        try:
            payload = json.loads(raw) if raw else {"version": 1, collection: []}
            entries = payload if isinstance(payload, list) else payload[collection]
            if not isinstance(entries, list) or not all(isinstance(item, dict) for item in entries):
                raise ValueError("invalid entries")
            if isinstance(payload, dict) and payload.get("version", 1) != 1:
                raise ValueError("unsupported schema")
            value = json.loads(params.get("value", "{}"))
        except (ValueError, KeyError, TypeError) as error:
            raise ControlError("Saved metadata is invalid; it was not overwritten") from error
        if not isinstance(value, dict):
            raise ControlError("metadata value must be an object")
        if dataset == "notes":
            # The presentation filters invalid notes. Never apply its visible
            # index to a malformed underlying list with different positions.
            if any(any(not isinstance(entry.get(field), str) or not entry[field].strip()
                       for field in fields) for entry in entries):
                raise ControlError("Saved notes contain invalid entries; they were not overwritten")
            try:
                index = int(params.get("index", "-1"))
            except ValueError as error:
                raise ControlError("invalid note index") from error
            if index < -1 or index >= len(entries):
                raise ControlError("the selected note no longer exists")
        else:
            key = params.get("key", "")
            index = next((i for i, entry in enumerate(entries) if entry.get("key") == key), -1)
            if index < 0 or action == "delete":
                raise ControlError("unknown metadata card")
        if action == "delete":
            if index < 0:
                raise ControlError("no note selected")
            entries.pop(index)
        else:
            if set(value) != fields or any(not isinstance(v, str) or not v.strip() or len(v) > 16384 for v in value.values()):
                raise ControlError("metadata fields must contain 1–16384 characters")
            normalized = {k: v.strip() for k, v in value.items()}
            if index < 0:
                entries.append(normalized)
            else:
                entries[index] = {**entries[index], **normalized}
        if isinstance(payload, list):
            payload = {"version": 1, collection: entries}
        text = json.dumps(payload, ensure_ascii=False, indent=2) + "\n"
        if raw:
            atomic_write_text(path.with_name(path.stem + ".backup.json"), raw, mode=0o600)
        atomic_write_text(path, text, mode=0o600)
    return {"ok": True, "module": "metadata", "action": action, "state": "success",
            "dataset": dataset, "key": params.get("key", ""), "content": text}
