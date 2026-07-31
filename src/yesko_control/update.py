"""Caelestia overlay, snapshot, update, and rollback orchestration."""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import tempfile
import time
from pathlib import Path
from typing import Any, Iterator

from .core import ControlError, integration_check, load_manifest, project_root, redact, utc_now


IMPORT_BLOCK = '// YESKO_CONTROL_CENTER_IMPORT_BEGIN\nimport "modules/yesko"\n// YESKO_CONTROL_CENTER_IMPORT_END'
INSTANCE_BLOCK = "// YESKO_CONTROL_CENTER_BEGIN\n    YeskoIntegration {}\n    // YESKO_CONTROL_CENTER_END"
HYPR_BLOCK = "# YESKO_CONTROL_CENTER_BEGIN\nbind = Super, Y, global, caelestia:yesko\n# YESKO_CONTROL_CENTER_END"
HYPR_LUA_BLOCK = '-- YESKO_CONTROL_CENTER_BEGIN\nhl.bind("SUPER + Y", hl.dsp.global("caelestia:yesko"))\n-- YESKO_CONTROL_CENTER_END'


def _replace_block(text: str, block: str, begin: str, end: str) -> str:
    start = text.find(begin)
    if start >= 0:
        finish = text.find(end, start)
        if finish < 0:
            raise ControlError(f"integration marker is incomplete: {begin}")
        finish += len(end)
        return text[:start] + block + text[finish:]
    return text


def _write_atomic(path: Path, text: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        if path.exists():
            os.chmod(temporary, path.stat().st_mode & 0o777)
        os.replace(temporary, path)
    finally:
        Path(temporary).unlink(missing_ok=True)


def _patch_shell(path: Path) -> None:
    if not path.is_file():
        raise ControlError(f"Caelestia shell was not found: {path}")
    text = path.read_text(encoding="utf-8")
    text = _replace_block(text, IMPORT_BLOCK, "// YESKO_CONTROL_CENTER_IMPORT_BEGIN", "// YESKO_CONTROL_CENTER_IMPORT_END")
    text = _replace_block(text, INSTANCE_BLOCK, "// YESKO_CONTROL_CENTER_BEGIN", "// YESKO_CONTROL_CENTER_END")
    if IMPORT_BLOCK not in text:
        anchor = 'import "modules/lock"'
        if anchor not in text:
            raise ControlError("Caelestia shell import anchor changed")
        text = text.replace(anchor, f"{anchor}\n{IMPORT_BLOCK}", 1)
    if INSTANCE_BLOCK not in text:
        anchor = "    BatteryMonitor {}"
        if anchor not in text:
            raise ControlError("Caelestia shell module anchor changed")
        text = text.replace(anchor, f"{anchor}\n    {INSTANCE_BLOCK}", 1)
    _write_atomic(path, text.rstrip() + "\n")


def _patch_hypr(path: Path) -> None:
    if not path.is_file():
        raise ControlError(f"Hyprland keybind file was not found: {path}")
    text = path.read_text(encoding="utf-8")
    text = _replace_block(text, HYPR_BLOCK, "# YESKO_CONTROL_CENTER_BEGIN", "# YESKO_CONTROL_CENTER_END")
    if HYPR_BLOCK not in text:
        text = text.rstrip() + "\n\n" + HYPR_BLOCK + "\n"
    _write_atomic(path, text)


def _patch_hypr_lua(path: Path) -> None:
    if not path.is_file():
        raise ControlError(f"Hyprland Lua keybind file was not found: {path}")
    text = path.read_text(encoding="utf-8")
    text = _replace_block(text, HYPR_LUA_BLOCK, "-- YESKO_CONTROL_CENTER_BEGIN", "-- YESKO_CONTROL_CENTER_END")
    if HYPR_LUA_BLOCK not in text:
        anchor = 'local fn   = require("hyprland.functions")'
        if anchor not in text:
            raise ControlError("Hyprland Lua keybind anchor changed")
        text = text.replace(anchor, f"{anchor}\n\n{HYPR_LUA_BLOCK}", 1)
    _write_atomic(path, text.rstrip() + "\n")


def _install_overlay(source: Path, target: Path) -> None:
    if not (source / "YeskoIntegration.qml").is_file():
        raise ControlError(f"YESKO QML source is incomplete: {source}")
    target.parent.mkdir(parents=True, exist_ok=True)
    temporary = Path(tempfile.mkdtemp(prefix=".yesko-overlay.", dir=target.parent))
    try:
        shutil.copytree(source, temporary / "yesko", dirs_exist_ok=True)
        if target.exists():
            shutil.rmtree(target)
        os.replace(temporary / "yesko", target)
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def _compile_broker() -> None:
    source = project_root() / "libexec" / "yesko-auth-broker.c"
    output = project_root() / "libexec" / "yesko-auth-broker"
    compiler = shutil.which("cc") or shutil.which("gcc") or shutil.which("clang")
    if not compiler:
        raise ControlError("a C compiler is required to build the authentication broker")
    result = subprocess.run(
        [compiler, "-std=c11", "-O2", "-D_POSIX_C_SOURCE=200809L", "-Wall", "-Wextra", "-Werror", str(source), "-o", str(output)],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    if result.returncode:
        raise ControlError(f"authentication broker build failed: {redact(result.stderr.strip())}")
    output.chmod(0o700)


def reapply() -> dict[str, Any]:
    manifest = load_manifest()
    source = project_root() / manifest["integration"]["qml_source"]
    target = Path(os.path.expanduser(manifest["integration"]["qml_target"]))
    shell = Path(os.path.expanduser(manifest["integration"]["shell"]))
    hypr = Path(os.path.expanduser(manifest["integration"]["hyprland"]))
    hypr_lua = Path(os.path.expanduser(manifest["integration"]["hyprland_lua"]))
    _install_overlay(source, target)
    _patch_shell(shell)
    _patch_hypr(hypr)
    _patch_hypr_lua(hypr_lua)
    _compile_broker()
    link = Path.home() / ".local" / "bin" / "yesko-control"
    link.parent.mkdir(parents=True, exist_ok=True)
    if link.is_symlink() or not link.exists():
        link.unlink(missing_ok=True)
        link.symlink_to(project_root() / "bin" / "yesko-control")
    result = integration_check()
    if not result["ok"]:
        raise ControlError(f"integration verification failed: {result['checks']}")
    return {"ok": True, "action": "reapply", "state": "success", "compatibility": result, "updated_at": utc_now()}


def preflight() -> dict[str, Any]:
    manifest = load_manifest()
    shell_root = Path(os.path.expanduser(manifest["integration"]["shell"])).parent
    required = {rel: (shell_root / rel).is_file() for rel in manifest["caelestia"]["required_qml"]}
    source_ok = (project_root() / manifest["integration"]["qml_source"] / "YeskoIntegration.qml").is_file()
    checks = {"project_overlay": source_ok, **required}
    return {"ok": all(checks.values()), "checks": checks, "minimum_shell": manifest["caelestia"]["minimum_shell"]}


def _snapshot_root() -> Path:
    override = os.environ.get("YESKO_SNAPSHOT_ROOT")
    return Path(override) if override else Path(os.path.expanduser(load_manifest()["snapshot"]["root"]))


def create_snapshot() -> Path:
    stamp = time.strftime("%Y%m%d-%H%M%S")
    destination = _snapshot_root() / stamp
    suffix = 0
    while destination.exists():
        suffix += 1
        destination = _snapshot_root() / f"{stamp}-{suffix}"
    files_root = destination / "files"
    files_root.mkdir(parents=True)
    copied: list[dict[str, Any]] = []
    paths = os.environ.get("YESKO_SNAPSHOT_PATHS_JSON")
    configured = json.loads(paths) if paths else load_manifest()["snapshot"]["paths"]
    if not isinstance(configured, list) or not all(isinstance(item, str) for item in configured):
        raise ControlError("snapshot paths must be a JSON string list")
    for raw in configured:
        source = Path(os.path.expanduser(raw)).resolve()
        record = {"source": str(source), "present": source.exists()}
        copied.append(record)
        if not source.exists():
            continue
        target = files_root / str(source).lstrip("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.is_dir():
            shutil.copytree(source, target, symlinks=True)
        else:
            shutil.copy2(source, target, follow_symlinks=False)
    metadata = {"schema": 1, "created_at": utc_now(), "paths": copied, "excludes_media_libraries": True}
    _write_atomic(destination / "snapshot.json", json.dumps(metadata, indent=2) + "\n")
    return destination


def _latest_snapshot() -> Path:
    root = _snapshot_root()
    options = sorted((path for path in root.glob("*") if (path / "snapshot.json").is_file()), reverse=True) if root.exists() else []
    if not options:
        raise ControlError("no YESKO update snapshot is available")
    return options[0]


def rollback(snapshot: str | None = None) -> dict[str, Any]:
    source = Path(snapshot).resolve() if snapshot else _latest_snapshot()
    try:
        metadata = json.loads((source / "snapshot.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ControlError(f"snapshot metadata is invalid: {error}") from error
    if metadata.get("schema") != 1 or not isinstance(metadata.get("paths"), list):
        raise ControlError("snapshot schema is unsupported")
    restored: list[str] = []
    for record in metadata["paths"]:
        target = Path(record["source"])
        archived = source / "files" / str(target).lstrip("/")
        if record.get("present"):
            if not archived.exists() and not archived.is_symlink():
                raise ControlError(f"snapshot is incomplete: {target}")
            if target.is_dir() and not target.is_symlink():
                shutil.rmtree(target)
            else:
                target.unlink(missing_ok=True)
            target.parent.mkdir(parents=True, exist_ok=True)
            if archived.is_dir() and not archived.is_symlink():
                shutil.copytree(archived, target, symlinks=True)
            else:
                shutil.copy2(archived, target, follow_symlinks=False)
        else:
            if target.is_dir() and not target.is_symlink():
                shutil.rmtree(target)
            else:
                target.unlink(missing_ok=True)
        restored.append(str(target))
    return {"ok": True, "action": "rollback", "state": "success", "snapshot": str(source), "restored": restored, "updated_at": utc_now()}


def _update_command() -> list[str]:
    override = os.environ.get("YESKO_UPDATE_COMMAND_JSON")
    if override:
        command = json.loads(override)
        if not isinstance(command, list) or not command or not all(isinstance(item, str) for item in command):
            raise ControlError("YESKO_UPDATE_COMMAND_JSON must be a JSON command list")
        return command
    return ["caelestia", "update", "--aur-helper", "yay", "--noconfirm"]


def _authenticate_update() -> None:
    if os.environ.get("YESKO_SKIP_AUTH") == "1":
        return
    broker = Path(os.environ.get("YESKO_AUTH_BROKER", project_root() / "libexec" / "yesko-auth-broker"))
    if not os.access(broker, os.X_OK):
        raise ControlError("authentication broker is unavailable")
    result = subprocess.run([str(broker), "updates", "authorize"], stdin=None, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, text=True, check=False, timeout=125)
    if result.returncode:
        raise ControlError(redact(result.stderr.strip()) or "authentication failed")


def run_update(*, auth_stdin: bool) -> Iterator[dict[str, Any]]:
    if not auth_stdin and os.environ.get("YESKO_SKIP_AUTH") != "1":
        raise ControlError("update requires --auth-stdin")
    _authenticate_update()
    yield {"ok": True, "event": "progress", "stage": "authentication", "state": "success", "message": "Authorization accepted"}
    snapshot = create_snapshot()
    yield {"ok": True, "event": "progress", "stage": "snapshot", "state": "success", "message": str(snapshot)}
    check = preflight()
    if not check["ok"]:
        yield {"ok": False, "event": "finished", "stage": "preflight", "state": "incompatible", "detail": check, "rollback_available": True, "snapshot": str(snapshot)}
        return
    yield {"ok": True, "event": "progress", "stage": "preflight", "state": "success", "message": "Custom layer is compatible"}
    command = _update_command()
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, bufsize=1, start_new_session=True)
    except OSError as error:
        yield {"ok": False, "event": "finished", "stage": "update", "state": "error", "error": str(error), "rollback_available": True, "snapshot": str(snapshot)}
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
                line = redact(line.rstrip())
                if line:
                    yield {"ok": True, "event": "progress", "stage": "update", "state": "loading", "message": line}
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
        yield {"ok": False, "event": "finished", "stage": "update", "state": "cancelled", "exit_code": 130,
               "rollback_available": True, "snapshot": str(snapshot)}
        return
    finally:
        for number, handler in old_handlers.items():
            signal.signal(number, handler)
    if code:
        yield {"ok": False, "event": "finished", "stage": "update", "state": "error", "exit_code": code, "rollback_available": True, "snapshot": str(snapshot)}
        return
    try:
        reapplied = reapply()
    except ControlError as error:
        yield {"ok": False, "event": "finished", "stage": "reapply", "state": "error", "error": str(error), "rollback_available": True, "snapshot": str(snapshot)}
        return
    yield {"ok": True, "event": "progress", "stage": "reapply", "state": "success", "detail": reapplied}
    verify = integration_check()
    yield {"ok": verify["ok"], "event": "finished", "stage": "verify", "state": "success" if verify["ok"] else "error",
           "detail": verify, "rollback_available": not verify["ok"], "snapshot": str(snapshot), "updated_at": utc_now()}
