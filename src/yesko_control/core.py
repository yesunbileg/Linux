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
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable, Iterator, Mapping


class ControlError(RuntimeError):
    """Expected, user-facing backend failure."""


def project_root() -> Path:
    return Path(os.environ.get("YESKO_CONTROL_ROOT", Path(__file__).resolve().parents[2])).resolve()


def load_manifest() -> dict[str, Any]:
    path = Path(os.environ.get("YESKO_CONTROL_MANIFEST", project_root() / "manifest.json"))
    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ControlError(f"manifest could not be loaded: {error}") from error
    if not isinstance(payload, dict) or payload.get("schema") != 1:
        raise ControlError("unsupported or invalid manifest")
    return payload


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


def atomic_json(path: Path, payload: Mapping[str, Any]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            json.dump(payload, handle, ensure_ascii=False, indent=2)
            handle.write("\n")
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(temporary, 0o600)
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


_REDACTIONS = (
    re.compile(r"(?i)(password|passwd|passphrase)\s*[:=]\s*\S+"),
    re.compile(r"(?i)(sudo\s+-S\s+)(\S+)")
)


def redact(text: str, secrets: Iterable[str] = ()) -> str:
    clean = text
    for pattern in _REDACTIONS:
        clean = pattern.sub(lambda match: f"{match.group(1)}=****", clean)
    for secret in secrets:
        if secret:
            clean = clean.replace(secret, "****")
    return clean


@dataclass(frozen=True)
class CommandResult:
    returncode: int
    stdout: str
    stderr: str
    duration_ms: int

    @property
    def ok(self) -> bool:
        return self.returncode == 0

    @property
    def output(self) -> str:
        return "\n".join(part for part in (self.stdout.strip(), self.stderr.strip()) if part)


def run_command(command: list[str], *, timeout: float = 15, stdin: Any = subprocess.DEVNULL,
                env: Mapping[str, str] | None = None) -> CommandResult:
    started = time.monotonic()
    try:
        result = subprocess.run(
            command,
            stdin=stdin,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            check=False,
            timeout=timeout,
            env=dict(env) if env is not None else None,
        )
        return CommandResult(
            result.returncode,
            redact(result.stdout),
            redact(result.stderr),
            round((time.monotonic() - started) * 1000),
        )
    except FileNotFoundError:
        return CommandResult(127, "", f"command not found: {command[0]}", 0)
    except subprocess.TimeoutExpired as error:
        output = error.stdout.decode(errors="replace") if isinstance(error.stdout, bytes) else (error.stdout or "")
        return CommandResult(124, redact(output), f"timed out after {timeout:g}s", round(timeout * 1000))
    except OSError as error:
        return CommandResult(126, "", str(error), 0)


def command_payload(result: CommandResult, *, module: str, action: str) -> dict[str, Any]:
    return {
        "ok": result.ok,
        "module": module,
        "action": action,
        "state": "success" if result.ok else "error",
        "exit_code": result.returncode,
        "output": result.output,
        "duration_ms": result.duration_ms,
        "updated_at": utc_now(),
    }


def _command(name: str) -> str:
    commands = load_manifest().get("commands", {})
    value = commands.get(name)
    if not isinstance(value, str):
        raise ControlError(f"command is not configured: {name}")
    return os.path.expanduser(value)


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
    enabled = any("TERMINAL-HOTKEYS/hypr/text-hotkeys.lua" in line and not line.lstrip().startswith("-- YESKO_DISABLED")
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
    payload = _status_from_command("touchpad", [_command("touchpad"), "--list"])
    try:
        detail = json.loads(payload["output"])
    except json.JSONDecodeError:
        detail = {}
    payload.update(detail=detail, enabled=detail.get("state") == "enabled")
    user_lua = Path.home() / ".config" / "caelestia" / "hypr-user.lua"
    lua_text = user_lua.read_text(encoding="utf-8") if user_lua.exists() else ""
    sensitivity = re.search(r"sensitivity\s*=\s*(-?\d+(?:\.\d+)?)", lua_text)
    profile = re.search(r"accel_profile\s*=\s*[\"'](flat|adaptive)[\"']", lua_text)
    scroll_factor = re.search(r"scroll_factor\s*=\s*(\d+(?:\.\d+)?)", lua_text)
    payload["pointer"] = {
        "sensitivity": float(sensitivity.group(1)) if sensitivity else 1.0,
        "accel_profile": profile.group(1) if profile else "flat",
        "adaptive": profile.group(1) == "adaptive" if profile else False,
        "scroll_factor": float(scroll_factor.group(1)) if scroll_factor else 0.3,
    }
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


def battery_status() -> dict[str, Any]:
    payload = _status_from_command("battery", [_command("battery"), "status"])
    match = re.search(r"battery:\s*([0-9?]+)%?,\s*(.+)", payload["output"], re.I)
    thresholds = re.search(r"thresholds:\s*start\s*(\d+)%?,\s*stop\s*(\d+)%?", payload["output"], re.I)
    payload.update(
        capacity=int(match.group(1)) if match and match.group(1).isdigit() else None,
        charging_state=match.group(2) if match else "unknown",
        start_threshold=int(thresholds.group(1)) if thresholds else None,
        end_threshold=int(thresholds.group(2)) if thresholds else None,
        full_mode="100 mode: ON" in payload["output"],
        auto_mode="armed" in payload["output"],
    )
    return payload


def network_status() -> dict[str, Any]:
    dns = run_command([_command("dns"), "status"])
    sudo = run_command([_command("sudo_session"), "status"])
    return {
        "ok": dns.ok and sudo.ok,
        "module": "network",
        "action": "status",
        "state": "ready" if dns.ok and sudo.ok else "degraded",
        "health": "pass" if dns.ok and sudo.ok else "warn",
        "dns": command_payload(dns, module="network", action="dns_status"),
        "sudo": command_payload(sudo, module="network", action="sudo_status"),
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
    }
    return {"ok": all(checks.values()), "checks": checks}


def updates_status() -> dict[str, Any]:
    check = integration_check()
    snapshot_root = Path(os.path.expanduser(load_manifest()["snapshot"]["root"]))
    snapshots = sorted((path for path in snapshot_root.glob("*") if path.is_dir()), reverse=True) if snapshot_root.exists() else []
    return {
        "ok": check["ok"],
        "module": "updates",
        "action": "status",
        "state": "ready" if check["ok"] else "incompatible",
        "health": "pass" if check["ok"] else "fail",
        "versions": _package_versions(),
        "compatibility": check,
        "last_backup": str(snapshots[0]) if snapshots else None,
        "rollback_available": bool(snapshots),
        "updated_at": utc_now(),
    }


def tools_status() -> dict[str, Any]:
    tools = {name: Path(_command(name)).exists() for name in ("align", "doctor")}
    tools.update(syncthing=shutil.which("syncthing") is not None)
    tools["ai_cli"] = any(shutil.which(name) for name in ("codex", "claude", "gemini"))
    checklist_path = load_manifest().get("state", {}).get("other_checklist", "")
    checklist = _read_json(checklist_path, {"items": []}).get("items", [])
    return {
        "ok": all(tools.values()),
        "module": "tools",
        "action": "status",
        "state": "ready" if all(tools.values()) else "degraded",
        "health": "pass" if all(tools.values()) else "warn",
        "tools": tools,
        "checklist": checklist,
        "updated_at": utc_now(),
    }


def health_status() -> dict[str, Any]:
    return _status_from_command("health", [_command("doctor"), "--self-test"], timeout=30)


STATUS_HANDLERS = {
    "hotkeys": hotkeys_status,
    "touchpad": touchpad_status,
    "media": media_status,
    "downloads": downloads_status,
    "battery": battery_status,
    "network": network_status,
    "updates": updates_status,
    "tools": tools_status,
    "health": health_status,
}


def status(module: str) -> dict[str, Any]:
    handler = STATUS_HANDLERS.get(module)
    if handler is None:
        raise ControlError(f"unknown module: {module}")
    return handler()


def snapshot() -> dict[str, Any]:
    modules: dict[str, Any] = {}
    for name, handler in STATUS_HANDLERS.items():
        try:
            modules[name] = handler()
        except Exception as error:  # keep one broken adapter from hiding all status
            modules[name] = {"ok": False, "module": name, "health": "fail", "state": "error", "error": redact(str(error))}
    passing = sum(item.get("health") == "pass" for item in modules.values())
    enabled = sum(bool(item.get("enabled") or item.get("floating_visible") or item.get("full_mode")) for item in modules.values())
    update = modules.get("updates", {})
    return {
        "ok": all(item.get("health") != "fail" for item in modules.values()),
        "contract": 1,
        "overview": {
            "health": f"{passing}/{len(modules)} healthy",
            "enabled_modules": enabled,
            "running_task": None,
            "last_update": update.get("updated_at"),
            "last_backup": update.get("last_backup"),
        },
        "modules": modules,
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


def _hotkey_mutation(action: str, params: Mapping[str, str]) -> dict[str, Any]:
    module_path = _command("hotkey_module")
    spec = importlib.util.spec_from_file_location("yesko_control_hotkeys", module_path)
    if spec is None or spec.loader is None:
        raise ControlError("hotkey backend could not be loaded")
    imported = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(imported)
    backend = imported.Backend()
    if action == "snippet_save":
        key = params.get("key", "")
        text = params.get("text", "")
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
        if "TERMINAL-HOTKEYS/hypr/text-hotkeys.lua" in line:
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
    ("network", "dns_on"), ("network", "dns_off"), ("network", "dns_rollback"),
    ("network", "sudo_5"), ("network", "sudo_15"), ("network", "sudo_30"),
    ("network", "sudo_reset"),
}


def _broker_path() -> str:
    override = os.environ.get("YESKO_AUTH_BROKER")
    return override or str(project_root() / "libexec" / "yesko-auth-broker")


def privileged_action(module: str, action: str) -> dict[str, Any]:
    if (module, action) not in PRIVILEGED_ACTIONS:
        raise ControlError("action is not in the privileged allowlist")
    broker = _broker_path()
    if not os.access(broker, os.X_OK):
        raise ControlError("authentication broker is not installed; run yesko-control update reapply")
    # stdin is inherited deliberately: Python never reads or stores the password.
    result = run_command([broker, module, action], timeout=125, stdin=None)
    return command_payload(result, module=module, action=action)


def action(module: str, name: str, params: Mapping[str, str], *, auth_stdin: bool = False) -> dict[str, Any]:
    if (module, name) in PRIVILEGED_ACTIONS:
        if not auth_stdin:
            raise ControlError("this action requires --auth-stdin")
        return privileged_action(module, name)

    command: list[str] | None = None
    if module == "hotkeys" and name in {"snippet_save", "snippet_delete"}:
        return _hotkey_mutation(name, params)
    if module == "hotkeys" and name in {"enable", "disable"}:
        return _set_hotkeys_enabled(name == "enable")
    if module == "hotkeys" and name in {"regenerate", "probe"}:
        command = [_command("hotkeys"), f"--{name}"]
    elif module == "touchpad" and name in {"enable", "disable"}:
        command = [_command("touchpad"), f"--{name}"]
    elif module == "touchpad" and name == "pointer_set":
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
        if name == "library":
            command = [_command("lyrics_library"), "--list"]
    elif module == "network" and name == "dns_check":
        command = [_command("dns"), "check"]
    elif module == "network" and name == "sudo_lock":
        command = [_command("sudo_session"), "lock"]
    elif module == "touchpad" and name == "calibrate":
        terminal = shutil.which("foot") or shutil.which("kitty")
        if not terminal:
            raise ControlError("no supported terminal is available")
        args = [terminal, "-e", _command("touchpad"), "calibrate"] if Path(terminal).name == "foot" else [terminal, _command("touchpad"), "calibrate"]
        subprocess.Popen(args, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                         stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "module": module, "action": name, "state": "success", "output": "Touchpad calibration opened", "updated_at": utc_now()}
    elif module == "tools" and name == "syncthing":
        service = run_command(["systemctl", "--user", "start", "syncthing.service"], timeout=15)
        if not service.ok:
            return command_payload(service, module=module, action=name)
        subprocess.Popen(["xdg-open", "http://127.0.0.1:8384"], stdin=subprocess.DEVNULL,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        return {"ok": True, "module": module, "action": name, "state": "success", "output": "Syncthing Web UI opened", "updated_at": utc_now()}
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
    elif module == "tools" and name == "checklist_toggle":
        state_path = Path(os.path.expanduser(load_manifest()["state"]["other_checklist"]))
        state = _read_json(str(state_path), {"items": []})
        try:
            index = int(params.get("index", "-1"))
            items = state["items"]
            items[index]["checked"] = not bool(items[index].get("checked"))
        except (ValueError, IndexError, KeyError, TypeError) as error:
            raise ControlError("invalid checklist index") from error
        atomic_json(state_path, state)
        return {"ok": True, "module": module, "action": name, "state": "success", "detail": state, "updated_at": utc_now()}
    else:
        raise ControlError(f"unsupported action: {module}/{name}")

    result = run_command(command, timeout=40)
    return command_payload(result, module=module, action=name)


def _validate_path(raw: str, *, directory: bool = True) -> str:
    if not raw or "\x00" in raw:
        raise ControlError("a path is required")
    path = Path(raw).expanduser()
    if directory and not path.is_dir():
        raise ControlError(f"folder does not exist: {path}")
    return str(path.resolve())


def task_command(module: str, name: str, params: Mapping[str, str]) -> list[str]:
    if module == "downloads" and name == "download":
        url = params.get("url", "").strip()
        if not re.fullmatch(r"https?://[^\s]+", url):
            raise ControlError("a valid http(s) URL is required")
        mode = params.get("mode", "video-1080")
        extras = params.get("extras", "none")
        if mode not in {"video-1080", "video-720", "video-480", "video-best", "audio-m4a", "audio-mp3", "playlist"}:
            raise ControlError("invalid download mode")
        if extras not in {"none", "thumbnail", "subs", "thumbnail-subs", "cover", "cover-thumbnail"}:
            raise ControlError("invalid download extras")
        output = params.get("output", str(Path.home() / "Downloads"))
        Path(output).expanduser().mkdir(parents=True, exist_ok=True)
        return [_command("downloader"), "--mode", mode, "--extras", extras, "--output", str(Path(output).expanduser()), "--yes", url]
    if module == "tools" and name == "align":
        source = _validate_path(params.get("source", ""))
        command = [_command("align")]
        anchor = params.get("anchor", "center")
        if anchor not in {"left", "center"}:
            raise ControlError("invalid alignment anchor")
        command += ["--anchor", anchor]
        for key, flag in (("anchor_x", "--anchor-x"), ("foot_line", "--foot-line"), ("range", "--range"), ("fps", "--fps")):
            value = params.get(key)
            if value:
                if key in {"anchor_x", "foot_line", "fps"} and not re.fullmatch(r"\d+", value):
                    raise ControlError(f"{key} must be a positive integer")
                if key == "range" and not re.fullmatch(r"\d+:\d+", value):
                    raise ControlError("range must use start:end")
                command += [flag, value]
        preset = params.get("preset")
        if preset:
            if preset != "jump":
                raise ControlError("invalid alignment preset")
            command += ["--preset", preset]
        command.append(source)
        return command
    if module == "health" and name == "full":
        return [_command("doctor"), "--full"]
    if module == "health" and name == "touchpad":
        return [_command("touchpad"), "--self-test"]
    if module == "health" and name == "hotkeys":
        return [_command("hotkeys"), "--probe"]
    raise ControlError(f"unsupported task: {module}/{name}")


def stream_task(module: str, name: str, params: Mapping[str, str]) -> Iterator[dict[str, Any]]:
    command = task_command(module, name, params)
    yield {"ok": True, "event": "started", "module": module, "action": name, "state": "loading", "at": utc_now()}
    started = time.monotonic()
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, bufsize=1, start_new_session=True)
    except OSError as error:
        yield {"ok": False, "event": "finished", "module": module, "action": name, "state": "error", "error": str(error), "exit_code": 126}
        return
    assert process.stdout is not None
    old_handlers = {number: signal.getsignal(number) for number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)}

    def cancel(_number: int, _frame: Any) -> None:
        raise KeyboardInterrupt

    for number in old_handlers:
        signal.signal(number, cancel)
    try:
        with process.stdout:
            for line in process.stdout:
                clean = redact(line.rstrip())
                if clean:
                    yield {"ok": True, "event": "progress", "module": module, "action": name, "state": "loading", "message": clean}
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
        yield {"ok": False, "event": "finished", "module": module, "action": name, "state": "cancelled", "exit_code": 130}
        return
    finally:
        for number, handler in old_handlers.items():
            signal.signal(number, handler)
    yield {
        "ok": code == 0,
        "event": "finished",
        "module": module,
        "action": name,
        "state": "success" if code == 0 else "error",
        "exit_code": code,
        "duration_ms": round((time.monotonic() - started) * 1000),
        "at": utc_now(),
    }
