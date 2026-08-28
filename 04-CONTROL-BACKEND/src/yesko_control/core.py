"""Backend contracts and allowlisted YESKO tool adapters."""

from __future__ import annotations

import importlib.util
import json
import os
import re
import signal
import shutil
import subprocess
import sys
import tempfile
import time
import uuid
from pathlib import Path
from typing import Any, Iterator, Mapping
from urllib.parse import urlsplit

from .config import auth_broker_path, command_path, integration_path, load_manifest, project_root
from .errors import ControlError
from .process import CommandResult, atomic_json, command_payload, redact, run_command, utc_now
from .repository import commit_changes, repository_status


def is_valid_http_url(raw: str) -> bool:
    """Return True for a concrete HTTP(S) resource URL with no whitespace."""
    text = raw.strip()
    if not text or any(char.isspace() for char in text):
        return False
    try:
        parsed = urlsplit(text)
    except ValueError:
        return False
    return parsed.scheme.lower() in {"http", "https"} and bool(parsed.netloc) and bool(parsed.path and parsed.path != "/")


_DOWNLOAD_EXTRA_NAMES = ("subs", "thumbnail", "cover")
_LEGACY_DOWNLOAD_EXTRAS = {
    "none": frozenset(),
    "subs": frozenset({"subs"}),
    "thumbnail": frozenset({"thumbnail"}),
    "cover": frozenset({"cover"}),
    "thumbnail-subs": frozenset({"thumbnail", "subs"}),
    "cover-thumbnail": frozenset({"cover", "thumbnail"}),
    "cover-subs": frozenset({"cover", "subs"}),
    "cover-thumbnail-subs": frozenset({"cover", "thumbnail", "subs"}),
}

# This is the single YESKO-facing hotkey contract.  Alt+0…9 are owned by the
# clipboard-history integration and therefore can never be saved as snippets.
_HOTKEY_KEY_RE = re.compile(r"^(?:[A-Z]|F(?:[1-9]|1[0-2]))$")


def is_valid_hotkey_key(raw: str) -> bool:
    """Return whether *raw* is a supported saved-text hotkey key."""
    return bool(_HOTKEY_KEY_RE.fullmatch(str(raw or "").strip().upper()))


def normalize_download_extras(raw: str) -> str:
    """Normalize legacy and comma-separated extras to a stable ordered value."""
    text = raw.strip().lower()
    if not text or text == "none":
        selected: set[str] = set()
    elif text in _LEGACY_DOWNLOAD_EXTRAS:
        selected = set(_LEGACY_DOWNLOAD_EXTRAS[text])
    else:
        selected = {part.strip() for part in text.split(",") if part.strip()}
    unknown = selected.difference(_DOWNLOAD_EXTRA_NAMES)
    if unknown:
        raise ControlError("invalid download extras: " + ", ".join(sorted(unknown)))
    ordered = [name for name in _DOWNLOAD_EXTRA_NAMES if name in selected]
    return ",".join(ordered) if ordered else "none"

def _normalized_state(value: Any, ok: bool) -> str:
    state = str(value or ("success" if ok else "error")).lower()
    if state in {"pass", "passed", "healthy", "ready"}:
        return "ready"
    if state in {"warn", "warning", "degraded", "partial"}:
        return "warning"
    if state in {"fail", "failed", "incompatible"}:
        return "error"
    return state


def _status_human_summary(payload: Mapping[str, Any]) -> str:
    if payload.get("summary"):
        return str(payload["summary"])
    module = str(payload.get("module", "system"))
    if payload.get("ok") is False or _normalized_state(payload.get("state"), False) == "error":
        labels = {
            "hotkeys": "Text shortcuts could not be checked.",
            "macros": "Action macros could not be checked.",
            "touchpad": "Touchpad settings could not be checked.",
            "media": "Lyrics settings could not be checked.",
            "downloads": "Download tools could not be checked.",
            "battery": "Battery status could not be read.",
            "network": "Network and security status could not be checked.",
            "updates": "Update compatibility could not be checked.",
            "repository": "Git repository could not be checked.",
            "tools": "Tool availability could not be checked.",
            "health": "Diagnostics could not be completed.",
        }
        return labels.get(module, "System status could not be checked.")
    if module == "hotkeys":
        return f"{int(payload.get('count', 0))} text shortcuts ready." if payload.get("enabled") else "Text shortcuts are off."
    if module == "macros":
        slots = payload.get("slots", []) if isinstance(payload.get("slots"), list) else []
        return f"{sum(item.get('saved') is True for item in slots)} of 6 action macros saved."
    if module == "touchpad":
        return "Caelestia/Hyprland input settings are ready."
    if module == "media":
        return "Floating lyrics are visible." if payload.get("floating_visible") else "Floating lyrics are hidden."
    if module == "downloads":
        return "Download tools are ready."
    if module == "battery":
        capacity = payload.get("capacity")
        mode = "Safe 80%" if payload.get("end_threshold") == 80 else "Full 100%" if payload.get("end_threshold") == 100 else "Battery mode ready"
        return f"Battery {capacity}% · {mode}." if isinstance(capacity, int) else f"{mode}."
    if module == "network":
        dns = payload.get("dns", {}) if isinstance(payload.get("dns"), dict) else {}
        if dns.get("healthy") is False:
            return "DNS needs attention."
        if dns.get("managed") is True:
            return "Private NextDNS is healthy."
        if dns.get("managed") is False:
            return "Standard DNS is active."
        return "Network status is ready."
    if module == "updates":
        return "YESKO integration is compatible." if payload.get("compatibility", {}).get("ok", payload.get("ok")) else "YESKO integration needs attention."
    if module == "repository":
        changes = len(payload.get("changes", []))
        return "Working tree is clean." if changes == 0 else f"{changes} uncommitted change(s) ready to review."
    if module == "tools":
        tools = payload.get("tools", {}) if isinstance(payload.get("tools"), dict) else {}
        return f"{sum(bool(value) for value in tools.values())} tools available."
    if module == "health":
        return "Diagnostics completed."
    return "Status is ready."


def _action_human_summary(payload: Mapping[str, Any]) -> str:
    if payload.get("summary"):
        return str(payload["summary"])
    module = str(payload.get("module", "system"))
    action = str(payload.get("action", "action"))
    success = payload.get("ok") is not False and _normalized_state(payload.get("state"), True) not in {"error", "cancelled"}
    if success:
        exact = {
            ("battery", "safe"): "Safe 80% battery mode is active.",
            ("battery", "full"): "Full 100% battery mode is active.",
            ("battery", "auto"): "Automatic 100% to 80% battery mode is active.",
            ("battery", "full_timer"): "Temporary Full 100% mode is active.",
            ("battery", "full_timer_cancel"): "Safe 80% protection was restored.",
            ("network", "dns_on"): "Private NextDNS was enabled.",
            ("network", "dns_off"): "Standard DNS was restored.",
            ("network", "dns_rollback"): "The previous DNS configuration was restored.",
            ("network", "dns_check"): "DNS test completed.",
            ("network", "dns_fallback_on"): "Automatic DNS fallback was enabled.",
            ("network", "dns_fallback_off"): "Automatic DNS fallback was disabled.",
            ("hotkeys", "snippet_save"): "Text shortcut saved.",
            ("hotkeys", "snippet_delete"): "Text shortcut deleted.",
            ("macros", "rename"): "Macro name updated.",
            ("macros", "delete"): "Macro deleted.",
            ("macros", "play"): "Macro playback started.",
            ("downloads", "download"): "Download completed.",
            ("media", "show"): "Floating lyrics opened.",
            ("media", "hide"): "Floating lyrics hidden.",
            ("media", "background_on"): "Lyrics background enabled.",
            ("media", "background_off"): "Lyrics background made transparent.",
            ("media", "library_import"): "Local lyrics imported.",
            ("media", "library_paste"): "Pasted lyrics saved.",
            ("media", "library_youtube"): "YouTube captions saved as lyrics.",
            ("media", "library_save"): "Selected lyrics saved locally.",
            ("media", "library_open"): "Lyrics library opened.",
            ("tools", "screen_to_text"): "Screen to Text capture started.",
            ("tools", "install_screen_text_language"): "Language installer opened.",
            ("updates", "backup"): "Safety backup created.",
            ("updates", "rollback"): "Selected backup restored.",
            ("repository", "commit"): "Changes committed and pushed to GitHub." if payload.get("pushed") else "Changes committed locally.",
        }
        return exact.get((module, action), str(payload.get("output") or "Action completed."))
    exact = {
        "battery": "Battery mode could not be changed. The previous confirmed mode remains shown. Review details, then try again.",
        "network": "The DNS change was not confirmed. The previous resolver state remains active.",
        "downloads": "Download did not complete. A partial file may remain in the selected folder. Review details before retrying.",
        "hotkeys": "The text shortcut was not saved. Your unsaved text remains in the editor.",
        "macros": "The macro action did not complete. The previous saved macro remains unchanged.",
        "touchpad": "Touchpad settings were not changed. Review details, then try again.",
        "updates": "Maintenance did not complete. Review the safety backup and technical details before retrying.",
        "health": "Diagnostics did not complete. No repair was applied automatically.",
        "tools": "The tool action did not complete. Review details and availability before retrying.",
        "media": "Lyrics settings were not changed. The last confirmed layout remains active.",
    }
    return exact.get(module, "The action did not complete. Review technical details, then try again.")


def normalize_ui_payload(payload: Mapping[str, Any], *, request_id: int | None = None) -> dict[str, Any]:
    """Add one stable UI envelope while retaining compatibility fields."""
    if all(key in payload for key in ("data", "humanSummary", "technicalDetails", "errorCode", "updatedAt", "requestId")):
        result = dict(payload)
        if request_id is not None:
            result["requestId"] = request_id
        return result
    result = dict(payload)
    ok = result.get("ok") is not False
    state = _normalized_state(result.get("state"), ok)
    technical = redact(str(result.get("technicalDetails") or result.get("output") or result.get("error") or ""))
    updated = str(result.get("updatedAt") or result.get("updated_at") or utc_now())
    action_name = str(result.get("action", "status"))
    if result.get("humanSummary"):
        summary = str(result["humanSummary"])
    elif state in {"running", "loading", "waiting", "auth", "confirming"}:
        summary = str(result.get("message") or result.get("stage") or "Working")
    else:
        summary = str(_status_human_summary(result) if action_name == "status" or action_name.endswith("_status") else _action_human_summary(result))
    excluded = {"data", "humanSummary", "technicalDetails", "errorCode", "updatedAt", "requestId"}
    data = {key: value for key, value in result.items() if key not in excluded and key not in {"output", "error"}}
    result.update(
        state=state,
        data=data,
        updatedAt=updated,
        requestId=request_id,
        errorCode=str(result.get("errorCode") or result.get("error_code") or result.get("exit_code") or ""),
        humanSummary=summary,
        technicalDetails=technical,
    )
    return result

def _command(name: str) -> str:
    """Compatibility wrapper for adapter tests and dynamic command lookup."""
    return command_path(name)


def _read_json(path: str, fallback: dict[str, Any]) -> dict[str, Any]:
    try:
        data = json.loads(Path(os.path.expanduser(path)).read_text(encoding="utf-8"))
        return data if isinstance(data, dict) else fallback
    except (OSError, json.JSONDecodeError):
        return fallback


def _status_from_command(module: str, command: list[str], timeout: float = 12) -> dict[str, Any]:
    result = run_command(command, timeout=timeout)
    payload = command_payload(result, module=module, action="status")
    payload["health"] = "pass" if result.ok else "fail"
    return payload


def hotkeys_status() -> dict[str, Any]:
    payload = _status_from_command("hotkeys", [_command("hotkeys"), "--list"])
    lines = [line for line in payload["output"].splitlines() if line.strip()]
    user_lua = Path.home() / ".config" / "caelestia" / "hypr-user.lua"
    lua_text = user_lua.read_text(encoding="utf-8") if user_lua.exists() else ""
    enabled = any("05-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua" in line and not line.lstrip().startswith("-- YESKO_DISABLED")
                  for line in lua_text.splitlines())
    snippet_dir = Path(_command("hotkey_module")).resolve().parents[2] / "config" / "runtime" / "snippets"
    snippets = []
    for path in sorted(snippet_dir.glob("alt-*.txt")):
        try:
            text = path.read_text(encoding="utf-8").strip()
        except OSError:
            continue
        snippets.append({"id": path.stem, "key": path.stem[4:].upper(), "text": text})
    payload.update(enabled=enabled, count=len(lines), bindings=lines, snippets=snippets)
    return payload


def touchpad_status() -> dict[str, Any]:
    user_lua = Path.home() / ".config" / "caelestia" / "hypr-user.lua"
    try:
        lua_text = user_lua.read_text(encoding="utf-8")
    except OSError as error:
        return {"ok": False, "module": "touchpad", "action": "status", "state": "error",
                "health": "fail", "error": f"Hyprland user configuration could not be read: {error}",
                "updated_at": utc_now()}
    sensitivity = re.search(r"sensitivity\s*=\s*(-?\d+(?:\.\d+)?)", lua_text)
    profile = re.search(r"accel_profile\s*=\s*[\"'](flat|adaptive)[\"']", lua_text)
    scroll_factor = re.search(r"scroll_factor\s*=\s*(\d+(?:\.\d+)?)", lua_text)
    gestures = Path.home() / ".config" / "hypr" / "hyprland" / "gestures.lua"
    try:
        gestures_text = gestures.read_text(encoding="utf-8")
    except OSError:
        gestures_text = ""
    custom_markers = ("YESKO-CONTROL-CENTER/06-TOUCHPAD", "touchpad-gestures.lua", "four-finger-tap")
    custom_layer_present = any(marker in gestures_text for marker in custom_markers)
    last_special_reopen = 'hl.exec_cmd("caelestia shell hypr cycleSpecialWorkspace previous")' in gestures_text
    payload = {
        "ok": not custom_layer_present,
        "module": "touchpad",
        "action": "status",
        "state": "error" if custom_layer_present else "ready",
        "health": "fail" if custom_layer_present else "pass",
        "enabled": True,
        "gesture_source": "caelestia/Hyprland upstream" + (" + last-special reopen" if last_special_reopen else ""),
        "last_special_reopen": last_special_reopen,
        "custom_layer_present": custom_layer_present,
        "updated_at": utc_now(),
    }
    payload["pointer"] = {
        "sensitivity": float(sensitivity.group(1)) if sensitivity else 1.0,
        "accel_profile": profile.group(1) if profile else "flat",
        "adaptive": profile.group(1) == "adaptive" if profile else False,
        "scroll_factor": float(scroll_factor.group(1)) if scroll_factor else 0.3,
    }
    if custom_layer_present:
        payload["error"] = "A removed YCC touchpad layer is still referenced by Hyprland gestures."
    return payload


def _set_pointer_settings(profile: str, sensitivity: float) -> dict[str, Any]:
    if profile not in {"flat", "adaptive"}:
        raise ControlError("pointer profile must be flat or adaptive")
    if not -1.0 <= sensitivity <= 1.0:
        raise ControlError("pointer sensitivity must be between -1.0 and 1.0")
    if not shutil.which("hyprctl"):
        raise ControlError("Hyprland control is unavailable")
    path = Path.home() / ".config" / "caelestia" / "hypr-user.lua"
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as error:
        raise ControlError(f"Hyprland user configuration could not be read: {error}") from error
    updated, profile_count = re.subn(r"(accel_profile\s*=\s*)[\"'](?:flat|adaptive)[\"']", lambda match: match.group(1) + f'"{profile}"', text, count=1)
    updated, sensitivity_count = re.subn(r"(sensitivity\s*=\s*)-?\d+(?:\.\d+)?", lambda match: match.group(1) + f"{sensitivity:g}", updated, count=1)
    if profile_count == 0 or sensitivity_count == 0:
        raise ControlError("Hyprland pointer settings were not found in hypr-user.lua")
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(updated)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)
    reload_result = run_command(["hyprctl", "reload"], timeout=8)
    if not reload_result.ok:
        raise ControlError(reload_result.output or "Hyprland could not reload the pointer settings")
    return {"ok": True, "module": "touchpad", "action": "pointer_set", "state": "success",
            "pointer": {"accel_profile": profile, "sensitivity": sensitivity}, "updated_at": utc_now()}


def _set_scroll_factor(factor: float) -> dict[str, Any]:
    if not 0.1 <= factor <= 2.0:
        raise ControlError("scroll factor must be between 0.1 and 2.0")
    path = Path.home() / ".config" / "caelestia" / "hypr-user.lua"
    try:
        text = path.read_text(encoding="utf-8")
    except OSError as error:
        raise ControlError(f"Hyprland user configuration could not be read: {error}") from error
    updated, count = re.subn(r"(scroll_factor\s*=\s*)\d+(?:\.\d+)?", lambda match: match.group(1) + f"{factor:g}", text, count=1)
    if count == 0:
        raise ControlError("touchpad scroll factor was not found in hypr-user.lua")
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(updated)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)
    reload_result = run_command(["hyprctl", "reload"], timeout=8)
    if not reload_result.ok:
        raise ControlError(reload_result.output or "Hyprland could not reload the scroll settings")
    return {"ok": True, "module": "touchpad", "action": "scroll_set", "state": "success", "scroll_factor": factor, "updated_at": utc_now()}


def media_status() -> dict[str, Any]:
    state_path = load_manifest().get("state", {}).get("floating_lyrics", "")
    state = _read_json(state_path, {})
    library = Path(_command("lyrics_library"))
    return {
        "ok": True,
        "module": "media",
        "action": "status",
        "state": "ready",
        "health": "pass" if library.exists() else "warn",
        "floating_visible": state.get("visible") is True,
        "transparent_background": state.get("transparentBackground", True) is True,
        "geometry": {key: state.get(key) for key in ("x", "y", "width", "height")},
        "library_available": library.exists(),
        "updated_at": utc_now(),
    }


def downloads_status() -> dict[str, Any]:
    return _status_from_command("downloads", [_command("downloader"), "--check"])


def download_probe(url: str) -> dict[str, Any]:
    if not is_valid_http_url(url):
        raise ControlError("a valid http(s) URL with a host and path is required")
    result = run_command([_command("downloader"), "--probe-json", url], timeout=45)
    if not result.ok:
        return command_payload(result, module="downloads", action="probe")
    try:
        candidates = [line.strip() for line in result.stdout.splitlines() if line.strip().startswith("{") and line.strip().endswith("}")]
        detail = json.loads(candidates[-1]) if candidates else {}
    except (json.JSONDecodeError, IndexError) as error:
        raise ControlError("video metadata was not returned as JSON") from error
    if not isinstance(detail, dict):
        raise ControlError("video metadata response was invalid")
    return {"ok": True, "module": "downloads", "action": "probe", "state": "success", "detail": detail, "updated_at": utc_now()}


def resolve_now_playing(title: str, artist: str, duration_ms: str) -> dict[str, Any]:
    title = " ".join(str(title).split())
    artist = " ".join(str(artist).split())
    try:
        duration = int(duration_ms)
    except ValueError as error:
        raise ControlError("duration must be an integer number of milliseconds") from error
    if not title or not artist or not 0 <= duration <= 86_400_000:
        raise ControlError("title, artist, and a valid duration are required for safe matching")
    result = run_command([
        _command("downloader"), "--resolve-now-playing-json", title,
        "--resolve-artist", artist, "--resolve-duration-ms", str(duration),
    ], timeout=40)
    if not result.ok:
        return command_payload(result, module="downloads", action="resolve_now_playing")
    try:
        candidates = [line.strip() for line in result.stdout.splitlines() if line.strip().startswith("{") and line.strip().endswith("}")]
        detail = json.loads(candidates[-1]) if candidates else {}
    except (json.JSONDecodeError, IndexError) as error:
        raise ControlError("now-playing search did not return JSON") from error
    if not isinstance(detail, dict):
        raise ControlError("now-playing search response was invalid")
    return {"ok": True, "module": "downloads", "action": "resolve_now_playing", "state": "success", "detail": detail, "updated_at": utc_now()}


def battery_status() -> dict[str, Any]:
    payload = _status_from_command("battery", [_command("battery"), "status"])
    match = re.search(r"battery:\s*([0-9?]+)%?,\s*(.+)", payload["output"], re.I)
    thresholds = re.search(r"thresholds:\s*start\s*(\d+)%?,\s*stop\s*(\d+)%?", payload["output"], re.I)
    capacity = int(match.group(1)) if match and match.group(1).isdigit() else None
    start_threshold = int(thresholds.group(1)) if thresholds else None
    end_threshold = int(thresholds.group(2)) if thresholds else None
    normalized_output = payload["output"].lower()
    full_mode = "100 mode: on" in normalized_output
    auto_mode = "armed" in normalized_output
    temporary_match = re.search(r"(?im)^\s*temporary\s+full\s*:\s*([^\n]+)$", payload["output"])
    temporary_deadline = temporary_match.group(1).strip() if temporary_match else None
    mode = "auto" if auto_mode else "full" if full_mode else "safe" if end_threshold is not None and end_threshold <= 85 else "unknown"
    payload.update(
        capacity=capacity,
        charging_state=match.group(2) if match else "unknown",
        start_threshold=start_threshold,
        end_threshold=end_threshold,
        full_mode=full_mode,
        auto_mode=auto_mode,
        mode=mode,
        protection_active=mode == "safe",
        temporary_full_active=bool(temporary_deadline and temporary_deadline.lower() != "inactive"),
        temporary_full_deadline=temporary_deadline,
    )
    return payload


def _explicit_status_bool(output: str, labels: tuple[str, ...], true_words: tuple[str, ...],
                          false_words: tuple[str, ...]) -> bool | None:
    """Read only explicitly labelled status values; unknown wording remains unknown."""
    for label in labels:
        match = re.search(rf"(?im)^\s*{label}\s*[:=]\s*([^\n]+)$", output)
        if not match:
            continue
        value = match.group(1).strip().lower()
        if any(re.search(rf"\b{word}\b", value) for word in true_words):
            return True
        if any(re.search(rf"\b{word}\b", value) for word in false_words):
            return False
    return None


def _normalize_dns_status(result: CommandResult) -> dict[str, Any]:
    payload = command_payload(result, module="network", action="dns_status")
    output = result.output
    managed = _explicit_status_bool(
        output,
        (r"managed(?:\s+dns)?", r"managed\s+policy"),
        ("on", "enabled", "active", "yes"),
        ("off", "disabled", "inactive", "no"),
    )
    healthy = _explicit_status_bool(
        output,
        (r"health", r"dns\s+(?:test|check)", r"resolver\s+health"),
        ("pass", "ok", "healthy", "working", "success"),
        ("fail", "failed", "error", "unhealthy", "broken"),
    )
    if not result.ok:
        healthy = False
    provider_match = re.search(r"(?im)^\s*(?:provider|resolver)\s*[:=]\s*([^\n]+)$", output)
    rollback_available = _explicit_status_bool(
        output,
        (r"rollback", r"backup"),
        ("available", "yes", "ready", "present"),
        ("unavailable", "no", "missing", "none"),
    )
    fallback_enabled = _explicit_status_bool(
        output,
        (r"auto\s+fallback", r"fallback"),
        ("enabled", "on", "active"),
        ("disabled", "off", "inactive"),
    )
    fallback_state_match = re.search(r"(?im)^\s*fallback\s+state\s*[:=]\s*([^\n]+)$", output)
    summary = (
        "DNS unavailable" if not result.ok
        else "Protected" if managed is True and healthy is True
        else "DNS needs attention" if managed is True and healthy is False
        else "Managed DNS" if managed is True
        else "Standard DNS" if managed is False
        else "Checking"
    )
    payload.update(
        managed=managed,
        healthy=healthy,
        provider=provider_match.group(1).strip() if provider_match else ("NextDNS" if managed is True else None),
        rollback_available=rollback_available,
        auto_fallback=fallback_enabled,
        fallback_state=fallback_state_match.group(1).strip() if fallback_state_match else ("private" if managed is True else "standard"),
        summary=summary,
    )
    return normalize_ui_payload(payload)


def network_status() -> dict[str, Any]:
    dns = run_command([_command("dns"), "status"])
    return {
        "ok": dns.ok,
        "module": "network",
        "action": "status",
        "state": "ready" if dns.ok else "degraded",
        "health": "pass" if dns.ok else "warn",
        "dns": _normalize_dns_status(dns),
        "updated_at": utc_now(),
    }


def _package_versions() -> dict[str, str]:
    result = run_command(["pacman", "-Q", "caelestia-shell", "caelestia-cli", "quickshell-git"], timeout=5)
    versions: dict[str, str] = {}
    for line in result.stdout.splitlines():
        parts = line.split(maxsplit=1)
        if len(parts) == 2:
            versions[parts[0]] = parts[1]
    return versions


def integration_check() -> dict[str, Any]:
    manifest = load_manifest()
    shell = Path(os.path.expanduser(manifest["integration"]["shell"]))
    hypr = Path(os.path.expanduser(manifest["integration"]["hyprland"]))
    hypr_lua = Path(os.path.expanduser(manifest["integration"].get("hyprland_lua", "")))
    target = Path(os.path.expanduser(manifest["integration"]["qml_target"]))
    launcher = integration_path("launcher")
    project_link = integration_path("project_link")
    broker = auth_broker_path()
    shell_text = shell.read_text(encoding="utf-8") if shell.exists() else ""
    hypr_text = hypr.read_text(encoding="utf-8") if hypr.exists() else ""
    hypr_lua_text = hypr_lua.read_text(encoding="utf-8") if hypr_lua.exists() else ""
    required = [shell.parent / rel for rel in manifest["caelestia"]["required_qml"]]
    checks = {
        "qml_overlay": (target / "YeskoIntegration.qml").is_file(),
        "shell_import": 'import "modules/yesko"' in shell_text,
        "shell_instance": "YeskoIntegration {}" in shell_text,
        "shortcut": manifest["integration"]["shortcut"] in hypr_text,
        "shortcut_lua": 'hl.bind("SUPER + Y", hl.dsp.global("caelestia:yesko"))' in hypr_lua_text,
        "nexus_components": all(path.is_file() for path in required),
        "launcher": launcher.is_symlink() and launcher.resolve() == (project_root() / "bin" / "yesko-control").resolve(),
        "project_link": project_link.is_symlink() and project_link.resolve() == project_root(),
        "auth_broker": broker.is_file() and os.access(broker, os.X_OK),
    }
    return {"ok": all(checks.values()), "checks": checks}


def _snapshot_status_record(path: Path) -> dict[str, Any]:
    metadata_path = path / "snapshot.json"
    try:
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError):
        return {
            "id": path.name,
            "path": str(path),
            "created_at": None,
            "complete": False,
            "size_bytes": None,
            "size_reliable": False,
            "affected_paths": [],
            "missing_archives": 1,
            "excludes_media_libraries": True,
        }

    records = metadata.get("paths")
    valid_schema = metadata.get("schema") in {1, 2} and isinstance(records, list)
    affected_paths: list[str] = []
    missing_archives = 0
    if valid_schema:
        for record in records:
            if not isinstance(record, dict) or not isinstance(record.get("source"), str):
                valid_schema = False
                continue
            source = record["source"]
            affected_paths.append(source)
            if record.get("present"):
                archived = path / "files" / source.lstrip("/")
                if not archived.exists() and not archived.is_symlink():
                    missing_archives += 1
    size = metadata.get("size_bytes")
    size_reliable = isinstance(size, int) and size >= 0
    return {
        "id": path.name,
        "path": str(path),
        "created_at": metadata.get("created_at"),
        "complete": bool(valid_schema and missing_archives == 0),
        "size_bytes": size if size_reliable else None,
        "size_reliable": size_reliable,
        "affected_paths": affected_paths,
        "categories": metadata.get("category_summary", {}),
        "missing_archives": missing_archives,
        "excludes_media_libraries": bool(metadata.get("excludes_media_libraries", True)),
    }


def updates_status() -> dict[str, Any]:
    check = integration_check()
    configured_root = os.environ.get("YESKO_SNAPSHOT_ROOT", load_manifest()["snapshot"]["root"])
    snapshot_root = Path(os.path.expanduser(configured_root))
    snapshot_paths = sorted(
        (path for path in snapshot_root.glob("*") if path.is_dir() and (path / "snapshot.json").is_file()),
        reverse=True,
    ) if snapshot_root.exists() else []
    all_snapshots = [_snapshot_status_record(path) for path in snapshot_paths]
    # Bound the status payload as well as the delegate count.  Recovery still
    # accepts an explicit snapshot path, while the UI receives the newest
    # practical window and can explain when older records are omitted.
    snapshot_limit = 100
    snapshots = all_snapshots[:snapshot_limit]
    complete_snapshots = [item for item in all_snapshots if item["complete"]]
    return {
        "ok": check["ok"],
        "module": "updates",
        "action": "status",
        "state": "ready" if check["ok"] else "incompatible",
        "health": "pass" if check["ok"] else "fail",
        "versions": _package_versions(),
        "compatibility": check,
        "snapshots": snapshots,
        "snapshot_total": len(all_snapshots),
        "snapshot_limit": snapshot_limit,
        "snapshot_truncated": len(all_snapshots) > len(snapshots),
        "last_backup": snapshots[0]["path"] if snapshots else None,
        "last_complete_backup": complete_snapshots[0]["path"] if complete_snapshots else None,
        "rollback_available": bool(complete_snapshots),
        "snapshot_root": str(snapshot_root),
        "updated_at": utc_now(),
    }


def _natural_sort_key(path: Path) -> list[Any]:
    return [int(part) if part.isdigit() else part.lower() for part in re.split(r"(\d+)", path.name)]


def _png_dimensions(path: Path) -> tuple[int | None, int | None]:
    try:
        header = path.read_bytes()[:24]
    except OSError:
        return None, None
    if len(header) >= 24 and header[:8] == b"\x89PNG\r\n\x1a\n" and header[12:16] == b"IHDR":
        return int.from_bytes(header[16:20], "big"), int.from_bytes(header[20:24], "big")
    return None, None


def frame_list(source: str, *, limit: int = 500) -> dict[str, Any]:
    folder = Path(_validate_path(source)).resolve()
    safe_limit = max(1, min(int(limit), 2_000))
    try:
        candidates = sorted(
            (path for path in folder.iterdir() if path.is_file() and path.suffix.lower() == ".png"),
            key=_natural_sort_key,
        )
    except OSError as error:
        raise ControlError(f"frame folder could not be read: {folder}") from error

    readable: list[tuple[Path, int, int]] = []
    invalid: list[str] = []
    for path in candidates:
        width, height = _png_dimensions(path)
        if width is None or height is None or width <= 0 or height <= 0:
            invalid.append(path.name)
            continue
        readable.append((path, width, height))

    frames = [
        {
            "index": index + 1,
            "name": path.name,
            "path": str(path.resolve()),
            "width": width,
            "height": height,
        }
        for index, (path, width, height) in enumerate(readable[:safe_limit])
    ]
    return {
        "ok": True,
        "module": "tools",
        "action": "frame_list",
        "state": "success",
        "source": str(folder),
        "frames": frames,
        "count": len(readable),
        "discovered": len(candidates),
        "returned": len(frames),
        "invalid_count": len(invalid),
        "invalid_names": invalid[:20],
        "truncated": len(readable) > safe_limit,
        "updated_at": utc_now(),
    }


def tools_status() -> dict[str, Any]:
    screen_to_text_command = _command("screen_to_text")
    installed_ocr_languages: list[str] = []
    tesseract = shutil.which("tesseract")
    if tesseract:
        language_result = run_command([tesseract, "--list-langs"], timeout=8)
        if language_result.ok:
            installed_ocr_languages = sorted({
                line.strip() for line in language_result.stdout.splitlines()
                if re.fullmatch(r"[a-z]{3}(?:_[a-z]{4})?", line.strip())
            })
    tools = {"doctor": Path(_command("doctor")).exists()}
    tools.update(
        syncthing=shutil.which("syncthing") is not None,
        codex=shutil.which("codex") is not None,
        claude=shutil.which("claude") is not None,
        gemini=shutil.which("gemini") is not None,
        screen_to_text=Path(screen_to_text_command).is_file() and os.access(screen_to_text_command, os.X_OK),
        screen_to_text_languages=installed_ocr_languages,
        pacman=shutil.which("pacman") is not None,
        terminal=(shutil.which("foot") or shutil.which("kitty")) is not None,
    )
    tools["ai_cli"] = any(tools[name] for name in ("codex", "claude", "gemini"))
    required_ok = tools["doctor"]
    return {
        "ok": required_ok,
        "module": "tools",
        "action": "status",
        "state": "ready" if required_ok else "degraded",
        "health": "pass" if required_ok else "warn",
        "tools": tools,
        "required_ok": required_ok,
        "updated_at": utc_now(),
    }


_DIAGNOSTIC_MODULES = ("input", "media", "power", "network", "maintenance", "tools", "core")


def _diagnostic_module(label: str) -> str | None:
    text = re.sub(r"[^a-z0-9]+", " ", label.lower()).strip()
    groups = {
        "input": ("input", "hotkey", "hotkeys", "touchpad", "gesture", "keyboard", "snippet"),
        "media": ("media", "lyrics", "download", "downloads", "yt dlp", "audio", "video"),
        "power": ("power", "battery", "charge", "charging"),
        "network": ("network", "dns", "resolver", "internet"),
        "maintenance": ("maintenance", "update", "updates", "overlay", "integration", "caelestia", "quickshell", "backup", "rollback"),
        "tools": ("tools", "tool", "syncthing", "codex", "claude", "gemini"),
        "core": ("core", "overall", "system", "yesko"),
    }
    for module, terms in groups.items():
        if any(re.search(rf"\b{re.escape(term)}\b", text) for term in terms):
            return module
    return None


def _diagnostic_state(value: str) -> str | None:
    text = value.lower().strip()
    if re.search(r"\b(pass|passed|ok|healthy|success|successful)\b", text):
        return "pass"
    if re.search(r"\b(warn|warning|degraded|partial|attention)\b", text):
        return "warning"
    if re.search(r"\b(fail|failed|error|broken|unhealthy)\b", text):
        return "fail"
    return None


def diagnostic_checks_from_output(output: str) -> dict[str, str]:
    checks = {module: "not_checked" for module in _DIAGNOSTIC_MODULES}
    rank = {"not_checked": 0, "pass": 1, "warning": 2, "fail": 3}
    for raw in output.splitlines():
        line = raw.strip().strip("[]")
        if not line:
            continue
        label = ""
        state_text = ""
        prefix = re.match(r"^(pass(?:ed)?|ok|healthy|success(?:ful)?|warn(?:ing)?|degraded|fail(?:ed)?|error|broken)\b[\s:=-]+(.+)$", line, re.I)
        if prefix:
            state_text, label = prefix.group(1), prefix.group(2)
        else:
            labelled = re.match(r"^(.+?)[\s]*[:=|>-][\s]*(pass(?:ed)?|ok|healthy|success(?:ful)?|warn(?:ing)?|degraded|fail(?:ed)?|error|broken)(?:\b.*)?$", line, re.I)
            if labelled:
                label, state_text = labelled.group(1), labelled.group(2)
        if not label:
            continue
        module = _diagnostic_module(label)
        state = _diagnostic_state(state_text)
        if module and state and rank[state] > rank[checks[module]]:
            checks[module] = state
    return checks


def health_status() -> dict[str, Any]:
    payload = _status_from_command("health", [_command("doctor"), "--self-test"], timeout=30)
    payload["checks"] = diagnostic_checks_from_output(payload.get("output", ""))
    return payload


def _macro_payload(result: CommandResult, *, action_name: str) -> dict[str, Any]:
    if not result.ok:
        return command_payload(result, module="macros", action=action_name)
    try:
        payload = json.loads(result.stdout)
    except json.JSONDecodeError as error:
        raise ControlError("macro recorder returned invalid JSON") from error
    if not isinstance(payload, dict) or payload.get("ok") is not True:
        raise ControlError("macro recorder returned an invalid response")
    payload["module"] = "macros"
    payload["action"] = action_name
    payload.setdefault("updated_at", utc_now())
    return payload


def macros_status() -> dict[str, Any]:
    result = run_command([_command("macro_recorder"), "status", "--json"], timeout=5)
    payload = _macro_payload(result, action_name="status")
    if payload.get("ok") is False:
        payload["health"] = "fail"
        return payload
    slots = payload.get("slots")
    if not isinstance(slots, list) or [item.get("slot") for item in slots if isinstance(item, dict)] != [5, 6, 7, 8, 9, 0]:
        raise ControlError("macro recorder returned invalid slot data")
    payload["health"] = "pass"
    payload["enabled"] = True
    return payload


STATUS_HANDLERS = {
    "hotkeys": hotkeys_status,
    "macros": macros_status,
    "touchpad": touchpad_status,
    "media": media_status,
    "downloads": downloads_status,
    "battery": battery_status,
    "network": network_status,
    "updates": updates_status,
    "repository": repository_status,
    "tools": tools_status,
    "health": health_status,
}


def status(module: str) -> dict[str, Any]:
    handler = STATUS_HANDLERS.get(module)
    if handler is None:
        raise ControlError(f"unknown module: {module}")
    return normalize_ui_payload(handler())



def ui_preferences() -> dict[str, Any]:
    """Return a conservative UI preference snapshot without guessing.

    An explicit YESKO_REDUCED_MOTION value wins. When it is absent, common
    user-owned desktop configuration files are inspected. Unknown stays full
    motion rather than claiming that the operating system requested reduction.
    """
    truthy = {"1", "true", "yes", "on", "reduce", "reduced"}
    falsey = {"0", "false", "no", "off", "full", "normal"}
    explicit = os.environ.get("YESKO_REDUCED_MOTION", "").strip().lower()
    if explicit in truthy:
        return {"reduced_motion": True, "motion_preference": "reduce", "source": "YESKO_REDUCED_MOTION", "reliable": True}
    if explicit in falsey:
        return {"reduced_motion": False, "motion_preference": "full", "source": "YESKO_REDUCED_MOTION", "reliable": True}

    gtk_candidates = (Path.home() / ".config/gtk-3.0/settings.ini", Path.home() / ".config/gtk-4.0/settings.ini")
    for path in gtk_candidates:
        try:
            text = path.read_text(encoding="utf-8")
        except OSError:
            continue
        match = re.search(r"^\s*gtk-enable-animations\s*=\s*(true|false|1|0)\s*$", text, re.I | re.M)
        if match:
            reduced = match.group(1).lower() in {"false", "0"}
            return {"reduced_motion": reduced, "motion_preference": "reduce" if reduced else "full", "source": str(path), "reliable": True}

    kde = Path.home() / ".config/kdeglobals"
    try:
        text = kde.read_text(encoding="utf-8")
    except OSError:
        text = ""
    match = re.search(r"^\s*AnimationDurationFactor\s*=\s*([0-9.]+)\s*$", text, re.I | re.M)
    if match:
        reduced = float(match.group(1)) <= 0.01
        return {"reduced_motion": reduced, "motion_preference": "reduce" if reduced else "full", "source": str(kde), "reliable": True}

    return {"reduced_motion": False, "motion_preference": "unknown", "source": "default", "reliable": False}

def snapshot() -> dict[str, Any]:
    modules: dict[str, Any] = {}
    for name, handler in STATUS_HANDLERS.items():
        try:
            modules[name] = normalize_ui_payload(handler())
        except Exception as error:  # keep one broken adapter from hiding all status
            modules[name] = normalize_ui_payload({"ok": False, "module": name, "action": "status", "health": "fail", "state": "error", "error": redact(str(error))})
        # `moduleData()` reads the compatibility fields at the top level. The
        # nested `data` copy is useful for standalone status responses but
        # would multiply the complete repository history inside a snapshot.
        modules[name].pop("data", None)
    passing = sum(item.get("health") == "pass" for item in modules.values())
    enabled = sum(bool(item.get("enabled") or item.get("floating_visible") or item.get("full_mode")) for item in modules.values())
    update = modules.get("updates", {})
    return {
        "ok": all(item.get("health") != "fail" for item in modules.values()),
        "module": "system",
        "action": "snapshot",
        "summary": "Control Center status refreshed.",
        "contract": 1,
        "overview": {
            "health": f"{passing}/{len(modules)} healthy",
            "enabled_modules": enabled,
            "running_task": None,
            "last_update": update.get("updated_at"),
            "last_backup": update.get("last_backup"),
        },
        "modules": modules,
        "ui_preferences": ui_preferences(),
        "generated_at": utc_now(),
    }


def _update_floating(**changes: Any) -> dict[str, Any]:
    state_path = Path(os.path.expanduser(load_manifest()["state"]["floating_lyrics"]))
    state = _read_json(str(state_path), {})
    defaults = {"visible": False, "transparentBackground": True, "x": 820, "y": 96, "width": 420, "height": 360}
    defaults.update(state)
    defaults.update(changes)
    atomic_json(state_path, defaults)
    return {"ok": True, "module": "media", "action": "update", "state": "success", "detail": defaults, "updated_at": utc_now()}


def _set_floating_geometry(params: Mapping[str, str]) -> dict[str, Any]:
    values: dict[str, int] = {}
    limits = {
        "x": (-16384, 16384),
        "y": (-16384, 16384),
        "width": (230, 4096),
        "height": (82, 4096),
    }
    for key, (minimum, maximum) in limits.items():
        raw = params.get(key, "")
        try:
            value = int(raw)
        except (TypeError, ValueError) as error:
            raise ControlError(f"lyrics {key} must be an integer") from error
        if not minimum <= value <= maximum:
            raise ControlError(f"lyrics {key} must be between {minimum} and {maximum}")
        values[key] = value
    result = _update_floating(**values)
    result["action"] = "geometry_set"
    return result


def _hotkey_mutation(action: str, params: Mapping[str, str]) -> dict[str, Any]:
    module_path = _command("hotkey_module")
    spec = importlib.util.spec_from_file_location("yesko_control_hotkeys", module_path)
    if spec is None or spec.loader is None:
        raise ControlError("hotkey backend could not be loaded")
    imported = importlib.util.module_from_spec(spec)
    # dataclasses (and other module-aware decorators) resolve the class module
    # through sys.modules while exec_module is running. Register the dynamic
    # module first so loading a valid hotkey backend cannot fail after import.
    sys.modules[spec.name] = imported
    spec.loader.exec_module(imported)
    backend = imported.Backend()
    if action == "snippet_save":
        key = params.get("key", "").strip().upper()
        text = params.get("text", "")
        if not is_valid_hotkey_key(key):
            raise ControlError("Use A-Z or F1-F12. Alt+0 through Alt+9 are reserved for clipboard history.")
        if not text:
            raise ControlError("snippet text cannot be empty")
        old_id = params.get("id") or None
        entry = backend.save(old_id, key, text)
        detail = {"id": entry.hotkey_id, "key": entry.key, "text": entry.text}
    elif action == "snippet_delete":
        hotkey_id = params.get("id", "")
        if not hotkey_id:
            raise ControlError("snippet id is required")
        backend.delete(hotkey_id)
        detail = {"id": hotkey_id}
    else:
        raise ControlError(f"unsupported hotkey mutation: {action}")
    return {"ok": True, "module": "hotkeys", "action": action, "state": "success", "detail": detail, "updated_at": utc_now()}


def _set_hotkeys_enabled(enabled: bool) -> dict[str, Any]:
    path = Path.home() / ".config" / "caelestia" / "hypr-user.lua"
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError as error:
        raise ControlError(f"hotkey integration file could not be read: {error}") from error
    found = False
    updated: list[str] = []
    for line in lines:
        if "05-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua" in line:
            found = True
            raw = line.removeprefix("-- YESKO_DISABLED ")
            updated.append(raw if enabled else "-- YESKO_DISABLED " + raw)
        else:
            updated.append(line)
    if not found:
        raise ControlError("terminal hotkey integration line was not found")
    data = "\n".join(updated).rstrip() + "\n"
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)
    reload_result = run_command(["hyprctl", "reload"], timeout=5)
    if not reload_result.ok:
        raise ControlError(reload_result.output or "Hyprland reload failed")
    return {"ok": True, "module": "hotkeys", "action": "enable" if enabled else "disable", "state": "success",
            "output": f"Text hotkeys {'enabled' if enabled else 'disabled'}", "updated_at": utc_now()}


PRIVILEGED_ACTIONS = {
    ("battery", "full"), ("battery", "safe"), ("battery", "auto"), ("battery", "install_timer"),
    ("battery", "full_timer"), ("battery", "full_timer_cancel"),
    ("network", "dns_on"), ("network", "dns_off"), ("network", "dns_rollback"),
    ("network", "dns_fallback_on"), ("network", "dns_fallback_off"),
}


def _broker_path() -> str:
    return str(auth_broker_path())


def privileged_action(module: str, action: str, params: Mapping[str, str] | None = None) -> dict[str, Any]:
    if (module, action) not in PRIVILEGED_ACTIONS:
        raise ControlError("action is not in the privileged allowlist")
    broker = _broker_path()
    if not os.access(broker, os.X_OK):
        raise ControlError("authentication broker is not installed; run yesko-control update reapply")
    # stdin is inherited deliberately: Python never reads or stores the password.
    command = [broker, module, action]
    if action == "full_timer":
        duration = str((params or {}).get("duration", ""))
        if not re.fullmatch(r"[1-9][0-9]{0,3}", duration):
            raise ControlError("temporary full duration must be a positive number of minutes")
        command.append(duration)
    result = run_command(command, timeout=125, stdin=None)
    return command_payload(result, module=module, action=action)


def _action_raw(module: str, name: str, params: Mapping[str, str], *, auth_stdin: bool = False) -> dict[str, Any]:
    if (module, name) in PRIVILEGED_ACTIONS:
        if not auth_stdin:
            raise ControlError("this action requires --auth-stdin")
        return privileged_action(module, name, params)

    command: list[str] | None = None
    if module == "hotkeys" and name in {"snippet_save", "snippet_delete"}:
        return _hotkey_mutation(name, params)
    if module == "macros":
        slot = str(params.get("slot", "")).strip()
        if slot not in {"5", "6", "7", "8", "9", "0"}:
            raise ControlError("macro slot must be one of 5, 6, 7, 8, 9, 0")
        helper = _command("macro_recorder")
        if name == "rename":
            macro_name = " ".join(str(params.get("name", "")).split()).strip()
            if not macro_name or len(macro_name) > 80:
                raise ControlError("macro name must be 1 to 80 characters")
            return _macro_payload(run_command([helper, "rename", "--slot", slot, "--name", macro_name], timeout=5), action_name=name)
        if name == "delete":
            return _macro_payload(run_command([helper, "delete", "--slot", slot], timeout=5), action_name=name)
        if name == "play":
            try:
                subprocess.Popen([helper, "play", "--slot", slot], stdin=subprocess.DEVNULL,
                                 stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            except OSError as error:
                raise ControlError(f"macro playback could not start: {error}") from error
            return {"ok": True, "module": module, "action": name, "state": "success",
                    "slot": int(slot), "output": f"Alt+{slot} playback started", "updated_at": utc_now()}
        raise ControlError(f"unsupported action: {module}/{name}")
    if module == "repository" and name == "commit":
        push = str(params.get("push", "false")).lower() in {"1", "true", "yes", "on"}
        return commit_changes(params.get("message", ""), push=push)
    if module == "hotkeys" and name in {"enable", "disable"}:
        return _set_hotkeys_enabled(name == "enable")
    if module == "hotkeys" and name in {"regenerate", "probe"}:
        command = [_command("hotkeys"), f"--{name}"]
    if module == "touchpad" and name == "pointer_set":
        try:
            sensitivity = float(params.get("sensitivity", "0"))
        except ValueError as error:
            raise ControlError("pointer sensitivity must be numeric") from error
        return _set_pointer_settings(params.get("profile", "adaptive"), sensitivity)
    elif module == "touchpad" and name == "scroll_set":
        try:
            factor = float(params.get("factor", "0.3"))
        except ValueError as error:
            raise ControlError("scroll factor must be numeric") from error
        return _set_scroll_factor(factor)
    elif module == "media":
        if name == "show":
            return _update_floating(visible=True)
        if name == "hide":
            return _update_floating(visible=False)
        if name == "background_on":
            return _update_floating(transparentBackground=False)
        if name == "background_off":
            return _update_floating(transparentBackground=True)
        if name == "reset":
            return _update_floating(x=820, y=96, width=420, height=360)
        if name == "geometry_set":
            return _set_floating_geometry(params)
        if name == "library":
            command = [_command("lyrics_library"), "--list"]
        elif name in {"library_import", "library_paste", "library_youtube", "library_save"}:
            helper = _command("lyrics_library")
            artist = str(params.get("artist", "")).strip()
            title = str(params.get("title", "")).strip()
            if not title:
                raise ControlError("an active track title is required")
            if name == "library_import":
                command = [helper, "import-dialog", artist, title]
            elif name == "library_paste":
                command = [helper, "paste-dialog", artist, title]
            elif name == "library_youtube":
                command = [helper, "youtube-captions", artist, title]
            else:
                backend_name = str(params.get("backend", "")).strip()
                candidate_id = str(params.get("candidate_id", "")).strip()
                if not backend_name or not candidate_id:
                    raise ControlError("a lyric candidate is required")
                command = [helper, "save-cache", backend_name, candidate_id, artist, title]
        elif name == "library_open":
            configured_library = os.environ.get("YESKO_LYRICS_DIR", load_manifest()["state"]["lyrics_library"])
            library = Path(configured_library).expanduser()
            library.mkdir(parents=True, exist_ok=True)
            executable = shutil.which("xdg-open")
            if not executable:
                raise ControlError("xdg-open is not available")
            subprocess.Popen([executable, str(library)], stdin=subprocess.DEVNULL,
                             stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            return {"ok": True, "module": module, "action": name, "state": "success",
                    "output": "Lyrics library opened", "updated_at": utc_now()}
    elif module == "network" and name == "dns_check":
        command = [_command("dns"), "check"]
    elif module == "network" and name == "dns_fallback_on":
        command = [_command("dns"), "fallback-on"]
    elif module == "network" and name == "dns_fallback_off":
        command = [_command("dns"), "fallback-off"]
    elif module == "downloads" and name == "probe":
        return download_probe(params.get("url", ""))
    elif module == "downloads" and name == "resolve_now_playing":
        return resolve_now_playing(params.get("title", ""), params.get("artist", ""), params.get("duration_ms", "0"))
    elif module == "tools" and name == "frame_list":
        return frame_list(params.get("source", ""))
    elif module == "tools" and name == "syncthing":
        service = run_command(["systemctl", "--user", "start", "syncthing.service"], timeout=15)
        if not service.ok:
            return command_payload(service, module=module, action=name)
        subprocess.Popen(["xdg-open", "http://127.0.0.1:8384"], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "module": module, "action": name, "state": "success", "output": "Syncthing Web UI opened", "updated_at": utc_now()}
    elif module == "tools" and name == "screen_to_text":
        command_path = _command("screen_to_text")
        if not os.access(command_path, os.X_OK):
            raise ControlError("Screen to Text is not installed")
        languages = str(params.get("languages", "eng+mon"))
        if not re.fullmatch(r"[a-z]{3}(?:_[a-z]{4})?(?:\+[a-z]{3}(?:_[a-z]{4})?)*", languages):
            raise ControlError("invalid OCR language selection")
        subprocess.Popen([command_path], env={**os.environ, "SCREEN_TO_TEXT_LANGUAGES": languages},
                         stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "module": module, "action": name, "state": "success",
                "output": "Screen to Text capture started; select a region.", "updated_at": utc_now()}
    elif module == "tools" and name == "install_screen_text_language":
        language = str(params.get("language", "")).strip().lower()
        if not re.fullmatch(r"[a-z]{3}(?:_[a-z]{4})?", language):
            raise ControlError("invalid OCR language")
        package = "tesseract-data-" + language
        terminal = shutil.which("foot") or shutil.which("kitty")
        if not terminal:
            raise ControlError("no supported terminal is available")
        command = ["sudo", "pacman", "-S", "--needed", package]
        args = [terminal, "-e", *command] if Path(terminal).name == "foot" else [terminal, *command]
        subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "module": module, "action": name, "state": "success",
                "output": f"Language installer opened for {package}.", "updated_at": utc_now()}
    elif module == "tools" and name.startswith("ai_"):
        cli = name.removeprefix("ai_")
        if cli not in {"codex", "claude", "gemini"} or not shutil.which(cli):
            raise ControlError("requested AI CLI is unavailable")
        terminal = shutil.which("foot") or shutil.which("kitty")
        if not terminal:
            raise ControlError("no supported terminal is available")
        args = [terminal, "-e", cli] if Path(terminal).name == "foot" else [terminal, cli]
        subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "module": module, "action": name, "state": "success", "output": f"{cli} opened", "updated_at": utc_now()}
    else:
        raise ControlError(f"unsupported action: {module}/{name}")

    result = run_command(command, timeout=40)
    return command_payload(result, module=module, action=name)


def action(module: str, name: str, params: Mapping[str, str], *, auth_stdin: bool = False) -> dict[str, Any]:
    return normalize_ui_payload(_action_raw(module, name, params, auth_stdin=auth_stdin))


def _validate_path(raw: str, *, directory: bool = True) -> str:
    if not raw or "\x00" in raw:
        raise ControlError("a path is required")
    path = Path(raw).expanduser()
    if directory and not path.is_dir():
        raise ControlError(f"folder does not exist: {path}")
    return str(path.resolve())


def task_command(module: str, name: str, params: Mapping[str, str]) -> list[str]:
    if module == "macros" and name == "record":
        slot = str(params.get("slot", "")).strip()
        macro_name = " ".join(str(params.get("name", "")).split()).strip()
        if slot not in {"5", "6", "7", "8", "9", "0"}:
            raise ControlError("macro slot must be one of 5, 6, 7, 8, 9, 0")
        if not macro_name or len(macro_name) > 80:
            raise ControlError("macro name must be 1 to 80 characters")
        return [_command("macro_recorder"), "record", "--slot", slot, "--name", macro_name]
    if module == "downloads" and name == "download":
        url = params.get("url", "").strip()
        if not is_valid_http_url(url):
            raise ControlError("a valid http(s) URL with a host and path is required")
        mode = params.get("mode", "video-1080")
        extras = normalize_download_extras(params.get("extras", "none"))
        if mode not in {"video-1080", "video-720", "video-480", "video-best", "audio-m4a", "audio-opus", "audio-mp3", "playlist"}:
            raise ControlError("invalid download mode")
        if mode.startswith("audio-") and {"subs"}.intersection(extras.split(",")):
            raise ControlError("subtitle extras are only valid for video modes")
        if mode.startswith("video-") and {"cover"}.intersection(extras.split(",")):
            raise ControlError("cover extras are only valid for audio modes")
        output = params.get("output", str(Path.home() / "Downloads"))
        Path(output).expanduser().mkdir(parents=True, exist_ok=True)
        return [_command("downloader"), "--mode", mode, "--extras", extras, "--output", str(Path(output).expanduser()), "--yes", url]
    if module == "health" and name == "full":
        return [_command("doctor"), "--full"]
    if module == "health" and name == "hotkeys":
        return [_command("hotkeys"), "--probe"]
    raise ControlError(f"unsupported task: {module}/{name}")


def stream_task(module: str, name: str, params: Mapping[str, str]) -> Iterator[dict[str, Any]]:
    task_id = uuid.uuid4().hex
    owner = str(params.get("owner", module))
    cancellable = True
    modes = [mode.strip() for mode in str(params.get("modes", "")).split(",") if mode.strip()]
    if not modes:
        modes = ["record"] if module == "macros" else [params.get("mode", "video-1080")]
    # Validate the first route before emitting the started event so invalid
    # requests retain the one-response CLI contract.
    validation_params = dict(params)
    validation_params["mode"] = modes[0]
    validation_params.pop("modes", None)
    extras_by_mode: dict[str, str] = {}
    raw_extras_by_mode = params.get("extras_by_mode", "")
    if raw_extras_by_mode:
        try:
            parsed_extras = json.loads(str(raw_extras_by_mode))
        except json.JSONDecodeError as error:
            raise ControlError("extras_by_mode must be valid JSON") from error
        if not isinstance(parsed_extras, dict) or not all(isinstance(key, str) and isinstance(value, str) for key, value in parsed_extras.items()):
            raise ControlError("extras_by_mode must be an object of mode names and extras")
        extras_by_mode = parsed_extras
    if extras_by_mode:
        validation_params["extras"] = extras_by_mode.get(modes[0], validation_params.get("extras", "none"))
    task_command(module, name, validation_params)
    yield {"ok": True, "event": "started", "task_id": task_id, "owner": owner, "cancellable": cancellable,
           "module": module, "action": name, "state": "loading", "at": utc_now(), "step_total": len(modes), "step": 0,
           "summary": f"{name} started"}
    started = time.monotonic()
    captured_output: list[str] = []
    final_code = 0
    mode_outputs: list[dict[str, Any]] = []
    old_handlers = {number: signal.getsignal(number) for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}

    def cancel(_number: int, _frame: Any) -> None:
        raise KeyboardInterrupt

    for index, mode in enumerate(modes, start=1):
        command_params = dict(params)
        command_params["mode"] = mode
        command_params.pop("modes", None)
        if extras_by_mode:
            command_params["extras"] = extras_by_mode.get(mode, command_params.get("extras", "none"))
        if module == "downloads" and name == "download" and len(modes) > 1:
            base_output = Path(command_params.get("output", str(Path.home() / "Downloads"))).expanduser()
            mode_output = base_output / f"yesko-{mode}"
            mode_output.mkdir(parents=True, exist_ok=True)
            command_params["output"] = str(mode_output)
        before_outputs: set[str] = set()
        if module == "downloads" and name == "download":
            output_dir = Path(command_params.get("output", str(Path.home() / "Downloads"))).expanduser()
            output_dir.mkdir(parents=True, exist_ok=True)
            before_outputs = {str(path.resolve()) for path in output_dir.rglob("*") if path.is_file()}
        try:
            command = task_command(module, name, command_params)
            process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, text=True, bufsize=1, start_new_session=True)
        except (OSError, ControlError) as error:
            error_event = {"ok": False, "event": "finished", "task_id": task_id, "owner": owner, "cancellable": cancellable,
                           "module": module, "action": name, "state": "error", "error": str(error),
                           "technical_details": str(error), "exit_code": 126, "failed_mode": mode}
            if mode_outputs:
                # Keep successful earlier modes visible when a later mode is
                # rejected before its process starts.
                error_event["outputs"] = mode_outputs
            yield error_event
            return
        assert process.stdout is not None
        for number in old_handlers:
            signal.signal(number, cancel)
        try:
            with process.stdout:
                for line in process.stdout:
                    clean = redact(line.rstrip())
                    if clean:
                        captured_output.append(clean)
                        event: dict[str, Any] = {"ok": True, "event": "progress", "task_id": task_id, "owner": owner,
                                                   "cancellable": cancellable, "module": module, "action": name, "state": "loading",
                                                   "stage": mode, "step": index, "step_total": len(modes), "message": clean}
                        progress = re.match(r"^__YESKO_PROGRESS__\|[^|]*\|\s*([0-9]+(?:\.[0-9]+)?)%?\|", clean)
                        if progress:
                            event["progress"] = ((index - 1) * 100 + float(progress.group(1))) / len(modes)
                            event["progress_reliable"] = True
                        yield event
            code = process.wait()
        except KeyboardInterrupt:
            try:
                os.killpg(process.pid, signal.SIGTERM)
            except ProcessLookupError:
                pass
            try:
                process.wait(timeout=4)
            except subprocess.TimeoutExpired:
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
            yield {"ok": False, "event": "finished", "task_id": task_id, "owner": owner, "cancellable": cancellable,
                   "module": module, "action": name, "state": "cancelled", "summary": "Task cancelled", "exit_code": 130}
            return
        finally:
            for number, handler in old_handlers.items():
                signal.signal(number, handler)
        final_code = code
        if module == "downloads" and name == "download" and code == 0:
            output_dir = Path(command_params.get("output", str(Path.home() / "Downloads"))).expanduser()
            outputs = sorted(str(path.resolve()) for path in output_dir.rglob("*") if path.is_file() and str(path.resolve()) not in before_outputs)
            if not outputs:
                # A downloader may legitimately report an existing file as
                # already complete.  Accept it only when it has the format
                # expected by the selected mode; helper scripts or unrelated
                # files in the folder must not count as success.
                suffixes = {
                    "video-1080": {".mp4", ".mkv", ".webm"},
                    "video-720": {".mp4", ".mkv", ".webm"},
                    "video-480": {".mp4", ".mkv", ".webm"},
                    "video-best": {".mp4", ".mkv", ".webm"},
                    "playlist": {".mp4", ".mkv", ".webm"},
                    "audio-m4a": {".m4a", ".mp4"},
                    "audio-opus": {".webm", ".opus"},
                    "audio-mp3": {".mp3"},
                }.get(mode, set())
                outputs = sorted(str(path.resolve()) for path in output_dir.rglob("*")
                                 if path.is_file() and path.suffix.lower() in suffixes)
            if not outputs:
                yield {"ok": False, "event": "finished", "task_id": task_id, "owner": owner, "cancellable": cancellable,
                       "module": module, "action": name, "stage": mode, "state": "error",
                       "error": f"Downloader reported success but produced no output for {mode}", "technical_details": "no output file", "exit_code": 1,
                       "outputs": mode_outputs, "failed_mode": mode}
                return
            mode_outputs.append({"mode": mode, "outputs": outputs})
        if code != 0:
            break
    final_event = {
        "ok": final_code == 0,
        "event": "finished",
        "task_id": task_id,
        "owner": owner,
        "cancellable": cancellable,
        "module": module,
        "action": name,
        "state": "success" if final_code == 0 else "error",
        "exit_code": final_code,
        "duration_ms": round((time.monotonic() - started) * 1000),
        "at": utc_now(),
        "summary": "Task completed" if final_code == 0 else "Task failed",
    }
    if module == "health":
        final_event["detail"] = {"checks": diagnostic_checks_from_output("\n".join(captured_output))}
    if mode_outputs:
        final_event["outputs"] = mode_outputs
    if final_code != 0:
        final_event["failed_mode"] = mode
    yield final_event
