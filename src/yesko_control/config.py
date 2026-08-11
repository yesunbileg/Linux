"""Manifest loading and host-path resolution for YESKO Control Center."""

from __future__ import annotations

import json
import os
import re
import shutil
from pathlib import Path
from typing import Any

from .errors import ControlError


MANIFEST_SCHEMA = 1
REQUIRED_COMMANDS = (
    "hotkeys",
    "hotkey_module",
    "touchpad",
    "downloader",
    "battery",
    "dns",
    "doctor",
    "align",
    "lyrics_library",
    "screen_to_text",
)
REQUIRED_INTEGRATION_PATHS = (
    "qml_source",
    "qml_target",
    "shell",
    "hyprland",
    "hyprland_lua",
    "launcher",
    "auth_broker",
    "project_link",
)


def project_root() -> Path:
    """Return the canonical checkout root used by this process."""
    configured = os.environ.get("YESKO_CONTROL_ROOT")
    return Path(configured).expanduser().resolve() if configured else Path(__file__).resolve().parents[2]


def _require_mapping(payload: dict[str, Any], key: str) -> dict[str, Any]:
    value = payload.get(key)
    if not isinstance(value, dict):
        raise ControlError(f"manifest section must be an object: {key}")
    return value


def load_manifest() -> dict[str, Any]:
    """Load and minimally validate the project manifest.

    Detailed runtime availability belongs to preflight checks. This validation
    catches malformed configuration early without assuming that optional host
    tools are installed on every development machine.
    """
    path = Path(os.environ.get("YESKO_CONTROL_MANIFEST", project_root() / "manifest.json")).expanduser()
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ControlError(f"manifest could not be loaded: {error}") from error
    if not isinstance(payload, dict) or payload.get("schema") != MANIFEST_SCHEMA:
        raise ControlError("unsupported or invalid manifest")

    commands = _require_mapping(payload, "commands")
    integration = _require_mapping(payload, "integration")
    repository = _require_mapping(payload, "repository")
    snapshot = _require_mapping(payload, "snapshot")
    state = _require_mapping(payload, "state")
    caelestia = _require_mapping(payload, "caelestia")

    missing_commands = [name for name in REQUIRED_COMMANDS if not isinstance(commands.get(name), str) or not commands[name].strip()]
    if missing_commands:
        raise ControlError("manifest commands are missing: " + ", ".join(missing_commands))
    missing_paths = [name for name in REQUIRED_INTEGRATION_PATHS if not isinstance(integration.get(name), str) or not integration[name].strip()]
    if missing_paths:
        raise ControlError("manifest integration paths are missing: " + ", ".join(missing_paths))
    if not isinstance(repository.get("root"), str):
        raise ControlError("manifest repository.root must be a path")
    if not isinstance(snapshot.get("root"), str) or not isinstance(snapshot.get("paths"), list):
        raise ControlError("manifest snapshot configuration is invalid")
    if not all(isinstance(item, str) and item for item in snapshot["paths"]):
        raise ControlError("manifest snapshot paths must be non-empty strings")
    for state_name in ("floating_lyrics", "lyrics_library"):
        if not isinstance(state.get(state_name), str) or not state[state_name]:
            raise ControlError(f"manifest state.{state_name} must be a path")
    if not isinstance(caelestia.get("required_qml"), list):
        raise ControlError("manifest caelestia.required_qml must be a list")
    return payload


def resolve_path(value: str, *, relative_to_project: bool = True) -> Path:
    """Expand a configured path and anchor relative values to the checkout."""
    path = Path(os.path.expanduser(value))
    if relative_to_project and not path.is_absolute():
        path = project_root() / path
    return path.resolve()


def command_path(name: str) -> str:
    """Resolve an external command with an explicit environment override.

    For example, `YESKO_COMMAND_DOWNLOADER` overrides the downloader entry.
    Manifest-relative paths make sibling-project layouts portable, while a
    bare executable name is resolved through PATH when possible.
    """
    environment_name = "YESKO_COMMAND_" + re.sub(r"[^A-Z0-9]", "_", name.upper())
    configured = os.environ.get(environment_name) or load_manifest()["commands"].get(name)
    if not isinstance(configured, str) or not configured.strip():
        raise ControlError(f"command is not configured: {name}")
    value = configured.strip()
    if "/" not in value:
        return shutil.which(value) or value
    return str(resolve_path(value))


def repository_root() -> Path:
    """Return the Git worktree YESKO is allowed to operate on."""
    configured = load_manifest()["repository"].get("root", ".")
    root = resolve_path(str(configured))
    if not (root / ".git").exists():
        raise ControlError(f"Git repository was not found: {root}")
    return root


def integration_path(name: str) -> Path:
    value = load_manifest()["integration"].get(name)
    if not isinstance(value, str) or not value:
        raise ControlError(f"integration path is not configured: {name}")
    path = Path(os.path.expanduser(value))
    if name == "qml_source" and not path.is_absolute():
        path = project_root() / path
    # Preserve the configured leaf instead of resolving it: launcher and
    # project_link are themselves managed symbolic links.
    return Path(os.path.abspath(path))


def auth_broker_path() -> Path:
    override = os.environ.get("YESKO_AUTH_BROKER")
    return resolve_path(override, relative_to_project=False) if override else integration_path("auth_broker")
