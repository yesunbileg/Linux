"""Caelestia overlay, snapshot, update, and rollback orchestration."""

from __future__ import annotations

import json
import os
import shutil
import signal
import subprocess
import tempfile
import time
import uuid
from pathlib import Path
from typing import Any, Iterator

from .core import ControlError, integration_check, load_manifest, project_root, redact, task_event, utc_now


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


def _path_size(path: Path) -> int:
    if path.is_file() or path.is_symlink():
        try:
            return path.lstat().st_size
        except OSError:
            return 0
    total = 0
    for child in path.rglob("*"):
        try:
            if child.is_file() or child.is_symlink():
                total += child.lstat().st_size
        except OSError:
            continue
    return total


def _snapshot_records_are_complete(source: Path, metadata: dict[str, Any]) -> bool:
    records = metadata.get("paths")
    if metadata.get("schema") not in {1, 2} or not isinstance(records, list):
        return False
    for record in records:
        if not isinstance(record, dict) or not isinstance(record.get("source"), str):
            return False
        if record.get("present"):
            archived = source / "files" / record["source"].lstrip("/")
            if not archived.exists() and not archived.is_symlink():
                return False
    return True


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
            def ignore_media(directory: str, names: list[str]) -> set[str]:
                excluded = {"Downloads", "download", "downloads", "media-library", "media_library", "lyrics-library", "lyrics_library"}
                return {name for name in names if name in excluded or name.endswith((".mp3", ".mp4", ".mkv", ".webm"))}
            shutil.copytree(source, target, symlinks=True, ignore=ignore_media)
        else:
            shutil.copy2(source, target, follow_symlinks=False)
    size_bytes = _path_size(files_root)
    # Schema 2 adds human-readable categories while retaining the exact path
    # records required to restore older and newer snapshots safely.
    category_names = {
        "hyprland_caelestia": (".config/hypr", ".config/quickshell", ".config/caelestia"),
        "yesko_runtime": ("YESKO-CONTROL-CENTER", "modules/yesko", "runtime", "manifest.json"),
        "input": ("hotkey", "touchpad", "hypr-user.lua"),
        "power": ("battery",),
        "network_recovery": ("dns", "resolver", "network"),
        "lyrics": ("lyric", "floating-lyrics"),
    }
    categories: dict[str, list[str]] = {key: [] for key in category_names}
    categories["yesko_runtime"].append("YESKO integration/runtime")
    for record in copied:
        source_name = str(record.get("source", "")).lower()
        matched = False
        for category, terms in category_names.items():
            if any(term.lower() in source_name for term in terms):
                categories[category].append(str(record["source"]))
                matched = True
        if not matched:
            categories.setdefault("other", []).append(str(record["source"]))
    metadata = {
        "schema": 2,
        "created_at": utc_now(),
        "paths": copied,
        "size_bytes": size_bytes,
        "complete": True,
        "excludes_media_libraries": True,
        "categories": categories,
        "category_summary": [
            "Hyprland/Caelestia", "YESKO integration/runtime", "hotkey snippets",
            "touchpad runtime", "battery state", "DNS recovery state", "lyrics settings",
        ],
        "excluded_patterns": ["downloaded media", "media libraries", "video/audio files"],
    }
    _write_atomic(destination / "snapshot.json", json.dumps(metadata, indent=2) + "\n")
    return destination


def _read_snapshot(path: Path) -> dict[str, Any]:
    try:
        metadata = json.loads((path / "snapshot.json").read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise ControlError(f"snapshot metadata is invalid: {error}") from error
    if not _snapshot_records_are_complete(path, metadata):
        raise ControlError("snapshot is incomplete or uses an unsupported schema")
    return metadata


def _latest_snapshot() -> Path:
    root = _snapshot_root()
    options = sorted((path for path in root.glob("*") if (path / "snapshot.json").is_file()), reverse=True) if root.exists() else []
    for option in options:
        try:
            _read_snapshot(option)
        except ControlError:
            continue
        return option
    raise ControlError("no complete YESKO update snapshot is available")


def _resolve_snapshot(snapshot: str | None) -> Path:
    root = _snapshot_root().resolve()
    source = Path(snapshot).expanduser().resolve() if snapshot else _latest_snapshot().resolve()
    try:
        source.relative_to(root)
    except ValueError as error:
        raise ControlError("snapshot must be inside the configured YESKO snapshot root") from error
    return source


def rollback(snapshot: str | None = None) -> dict[str, Any]:
    source = _resolve_snapshot(snapshot)
    metadata = _read_snapshot(source)

    # Preserve the exact current state before replacing any target. If this fails,
    # rollback aborts without changing the system.
    safety_snapshot = create_snapshot()

    restored: list[str] = []
    for record in metadata["paths"]:
        target = Path(record["source"])
        archived = source / "files" / str(target).lstrip("/")
        if record.get("present"):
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
    return {
        "ok": True,
        "action": "rollback",
        "state": "success",
        "snapshot": str(source),
        "safety_snapshot": str(safety_snapshot),
        "restored": restored,
        "updated_at": utc_now(),
    }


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
    task_id = uuid.uuid4().hex
    owner = "maintenance"
    _authenticate_update()
    yield task_event(task_id=task_id, owner=owner, stage="authentication", step=1, step_total=6,
                     summary="Authorization accepted", event="progress", state="success", message="Authorization accepted", ok=True)
    snapshot = create_snapshot()
    yield task_event(task_id=task_id, owner=owner, stage="snapshot", step=2, step_total=6,
                     summary="Safety backup created", technical_details=str(snapshot), event="progress", state="success", message="Safety backup created", snapshot=str(snapshot), ok=True)
    check = preflight()
    if not check["ok"]:
        yield task_event(task_id=task_id, owner=owner, stage="preflight", step=3, step_total=6, summary="Caelestia compatibility check failed", event="finished", state="incompatible", detail=check, rollback_available=True, snapshot=str(snapshot), ok=False)
        return
    yield task_event(task_id=task_id, owner=owner, stage="preflight", step=3, step_total=6, summary="Custom layer is compatible", event="progress", state="success", message="Custom layer is compatible", ok=True)
    command = _update_command()
    try:
        process = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
                                   stderr=subprocess.STDOUT, text=True, bufsize=1, start_new_session=True)
    except OSError as error:
        yield task_event(task_id=task_id, owner=owner, stage="update", step=4, step_total=6, summary="Update could not start", technical_details=str(error), event="finished", state="error", error=str(error), rollback_available=True, snapshot=str(snapshot), ok=False)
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
                    yield task_event(task_id=task_id, owner=owner, stage="update", step=4, step_total=6, summary=line, technical_details=line, event="progress", state="loading", message=line, ok=True)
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
        yield task_event(task_id=task_id, owner=owner, stage="update", step=4, step_total=6, summary="Update cancelled", event="finished", state="cancelled", exit_code=130, rollback_available=True, snapshot=str(snapshot), ok=False)
        return
    finally:
        for number, handler in old_handlers.items():
            signal.signal(number, handler)
    if code:
        yield task_event(task_id=task_id, owner=owner, stage="update", step=4, step_total=6, summary="Update failed", event="finished", state="error", exit_code=code, rollback_available=True, snapshot=str(snapshot), ok=False)
        return
    try:
        reapplied = reapply()
    except ControlError as error:
        yield task_event(task_id=task_id, owner=owner, stage="reapply", step=5, step_total=6, summary="YESKO integration could not be reapplied", technical_details=str(error), event="finished", state="error", error=str(error), rollback_available=True, snapshot=str(snapshot), ok=False)
        return
    yield task_event(task_id=task_id, owner=owner, stage="reapply", step=5, step_total=6, summary="YESKO integration reapplied", event="progress", state="success", detail=reapplied, ok=True)
    verify = integration_check()
    yield task_event(task_id=task_id, owner=owner, stage="verify", step=6, step_total=6,
                     progress=100.0 if verify["ok"] else None, progress_reliable=verify["ok"],
                     summary="Update verified" if verify["ok"] else "Verification failed", event="finished",
                     state="success" if verify["ok"] else "error", detail=verify,
                     rollback_available=not verify["ok"], snapshot=str(snapshot), updated_at=utc_now(), ok=verify["ok"])
