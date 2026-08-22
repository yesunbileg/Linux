"""Validated paths and external endpoints used by TERMINAL-DASHBOARD."""

from __future__ import annotations

import json
import os
from pathlib import Path
from typing import Any


PROJECT_ROOT = Path(
    os.environ.get(
        "TERMINAL_DASHBOARD_ROOT",
        Path(__file__).resolve().parents[2],
    )
).resolve()
WORKSPACE_ROOT = Path(
    os.environ.get("TERMINAL_DASHBOARD_WORKSPACE_ROOT", PROJECT_ROOT.parent)
).resolve()
PATHS_CONFIG = Path(
    os.environ.get("YESKO_PATHS_CONFIG", PROJECT_ROOT / "config" / "paths.json")
).resolve()


def _load_config() -> dict[str, Any]:
    try:
        payload = json.loads(PATHS_CONFIG.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise RuntimeError(f"Dashboard path config could not be loaded: {error}") from error
    if not isinstance(payload, dict):
        raise RuntimeError("Dashboard path config must be a JSON object")
    return payload


_CONFIG = _load_config()


def _section(name: str) -> dict[str, str]:
    section = _CONFIG.get(name)
    if not isinstance(section, dict) or not all(
        isinstance(key, str) and isinstance(value, str)
        for key, value in section.items()
    ):
        raise RuntimeError(f"Dashboard path config section is invalid: {name}")
    return section


def project_path(name: str) -> Path:
    return WORKSPACE_ROOT / _section("projects")[name]


def tool_path(name: str) -> Path:
    return WORKSPACE_ROOT / _section("tools")[name]


TEXT_HOTKEYS_PROJECT = project_path("terminal_hotkeys")
TOUCHPAD_PROJECT = project_path("touchpad_gestures")
YOUTUBE_DOWNLOADER_PROJECT = project_path("youtube_downloader")
BATTERY_PROJECT = project_path("battery_control")
SYSTEM_DOCTOR_PROJECT = project_path("system_doctor")
ZUGEER_ALIGN_PROJECT = project_path("zugeer_align")
DNS_NETWORK_PROJECT = project_path("dns_network_control")
CAELESTIA_CONTROL_PROJECT = project_path("caelestia_control")
WALLPAPER_CONTROL_PROJECT = project_path("wallpaper_control")
SUDO_SESSION_PROJECT = project_path("sudo_session_control")
YESKO_RUNTIME_PROJECT = project_path("yesko_runtime")

HOTKEY_MODULE = tool_path("hotkey_module")
TOUCHPAD_TOOL = tool_path("touchpad")
YT_TOOL = tool_path("youtube_downloader")
BATTERY_TOOL = tool_path("battery")
DOCTOR_TOOL = tool_path("system_doctor")
ZUGEER_ALIGN_TOOL = tool_path("zugeer_align")
DNS_TOOL = tool_path("dns")
WALLPAPER_TOOL = tool_path("wallpaper")
SUDO_SESSION_TOOL = tool_path("sudo_session")

_DASHBOARD = _section("dashboard")
_EXTERNAL = _section("external")
OTHER_CHECKLIST_PATH = Path(
    os.environ.get(
        "YESKO_OTHER_CHECKLIST_PATH",
        PROJECT_ROOT / _DASHBOARD["other_checklist"],
    )
)
FLOATING_LYRICS_STATE_PATH = Path(
    os.environ.get(
        "YESKO_FLOATING_LYRICS_STATE_PATH",
        CAELESTIA_CONTROL_PROJECT / "config" / "floating-lyrics.json",
    )
)
SYNCTHING_WEB_GUI = os.environ.get(
    "YESKO_SYNCTHING_WEB_GUI", _EXTERNAL["syncthing_web_gui"]
)
YESKO_AUDIO = Path(
    os.environ.get("YESKO_AUDIO_PATH", PROJECT_ROOT / _DASHBOARD["audio"])
)
