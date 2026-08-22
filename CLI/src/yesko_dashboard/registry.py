"""Validated root-menu registry shared by rendering and routing."""

from __future__ import annotations

import json
import os
from dataclasses import dataclass
from pathlib import Path

try:
    from .paths import PROJECT_ROOT
except ImportError:
    from paths import PROJECT_ROOT  # type: ignore[no-redef]


@dataclass(frozen=True)
class RootMenuEntry:
    shortcut: str
    title: str
    command: str
    description: str
    emoji: str
    section: str
    route: str


REGISTRY_PATH = Path(
    os.environ.get("YESKO_TOOLS_CONFIG", PROJECT_ROOT / "config" / "tools.json")
).resolve()


def load_root_menu(path: Path = REGISTRY_PATH) -> tuple[RootMenuEntry, ...]:
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise RuntimeError(f"Dashboard tool registry could not be loaded: {error}") from error
    if not isinstance(payload, list):
        raise RuntimeError("Dashboard tool registry must be a JSON list")

    entries: list[RootMenuEntry] = []
    for index, raw in enumerate(payload):
        if not isinstance(raw, dict):
            raise RuntimeError(f"Dashboard tool registry entry {index} is not an object")
        try:
            entry = RootMenuEntry(
                **{
                    field: raw[field]
                    for field in RootMenuEntry.__dataclass_fields__
                }
            )
        except (KeyError, TypeError) as error:
            raise RuntimeError(
                f"Dashboard tool registry entry {index} is invalid: {error}"
            ) from error
        if not all(isinstance(value, str) and value for value in vars(entry).values()):
            raise RuntimeError(f"Dashboard tool registry entry {index} has empty fields")
        if entry.section not in {"tool", "portal"}:
            raise RuntimeError(
                f"Dashboard tool registry entry {index} has invalid section"
            )
        entries.append(entry)

    shortcuts = [entry.shortcut.casefold() for entry in entries]
    routes = [entry.route for entry in entries]
    if len(shortcuts) != len(set(shortcuts)):
        raise RuntimeError("Dashboard tool registry has duplicate shortcuts")
    if len(routes) != len(set(routes)):
        raise RuntimeError("Dashboard tool registry has duplicate routes")
    return tuple(entries)


ROOT_MENU = load_root_menu()
