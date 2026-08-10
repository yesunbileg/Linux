"""Caelestia overlay, snapshot, update, and rollback orchestration."""

from __future__ import annotations

import json
import hashlib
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
STOCK_MEDIA_FILES = (
    "modules/dashboard/Media.qml",
    "modules/dashboard/media/LyricsAndSelector.qml",
    "modules/dashboard/media/LyricList.qml",
    "modules/drawers/Interactions.qml",
    "modules/drawers/Panels.qml",
    "modules/drawers/Regions.qml",
)
LEGACY_LYRICS_FILES = (
    "services/FloatingLyrics.qml",
    "services/LocalLyrics.qml",
    "modules/dashboard/FloatingLyricsPanel.qml",
    "modules/dashboard/FloatingLyricsDragProxy.qml",
    "modules/dashboard/media/LyricsLibraryMenu.qml",
)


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


def _restore_stock_media_lyrics(manifest: dict[str, Any], local_root: Path) -> dict[str, Any]:
    """Remove the old Caelestia Lyrics patch while keeping YESKO's controls."""
    configured = manifest.get("caelestia", {}).get("stock_root", "/etc/xdg/quickshell/caelestia")
    stock_root = Path(os.path.expanduser(str(configured))).resolve()
    restored: list[str] = []
    removed: list[str] = []
    if not stock_root.is_dir() or stock_root == local_root.resolve():
        return {"stock_available": stock_root.is_dir(), "restored": restored, "removed": removed}
    for relative in STOCK_MEDIA_FILES:
        source = stock_root / relative
        target = local_root / relative
        if not source.is_file():
            continue
        target.parent.mkdir(parents=True, exist_ok=True)
        temporary = Path(tempfile.mkstemp(prefix=f".{target.name}.", dir=target.parent)[1])
        try:
            shutil.copy2(source, temporary)
            os.replace(temporary, target)
            restored.append(relative)
        finally:
            temporary.unlink(missing_ok=True)
    for relative in LEGACY_LYRICS_FILES:
        target = local_root / relative
        if target.is_dir():
            shutil.rmtree(target)
            removed.append(relative)
        elif target.exists():
            target.unlink()
            removed.append(relative)
    return {"stock_available": True, "restored": restored, "removed": removed}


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
    stock_media = _restore_stock_media_lyrics(manifest, shell.parent)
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
    return {"ok": True, "action": "reapply", "state": "success", "compatibility": result,
            "stock_media": stock_media, "updated_at": utc_now()}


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
    categories: dict[str, list[str]] = {}
    paths = os.environ.get("YESKO_SNAPSHOT_PATHS_JSON")
    configured = json.loads(paths) if paths else load_manifest()["snapshot"]["paths"]
    if not isinstance(configured, list) or not all(isinstance(item, str) for item in configured):
        raise ControlError("snapshot paths must be a JSON string list")
    for raw in configured:
        expanded = Path(os.path.expanduser(raw))
        # Relative manifest paths belong to the checked-out YESKO project,
        # not to whichever directory happens to launch the CLI.  This keeps
        # snapshots and rollback portable across clean checkouts.
        source = (project_root() / expanded if not expanded.is_absolute() else expanded).resolve()
        record = {"source": str(source), "present": source.exists()}
        copied.append(record)
        category = (
            "hyprland_caelestia" if ".config/hypr" in str(source) or ".config/quickshell/caelestia" in str(source) or ".config/caelestia" in str(source)
            else "yesko_runtime" if "YESKO-CONTROL-CENTER" in str(source) or ".config/systemd/user" in str(source)
            else "integration"
        )
        categories.setdefault(category, []).append(str(source))
        if not source.exists():
            continue
        target = files_root / str(source).lstrip("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.is_dir():
            shutil.copytree(source, target, symlinks=True)
        else:
            shutil.copy2(source, target, follow_symlinks=False)
    size_bytes = _path_size(files_root)
    metadata = {
        "schema": 2,
        "created_at": utc_now(),
        "paths": copied,
        "categories": categories,
        "category_summary": {key: len(value) for key, value in categories.items()},
        "size_bytes": size_bytes,
        "complete": True,
        "excludes_media_libraries": True,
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


def _remove_target(target: Path) -> None:
    if target.is_dir() and not target.is_symlink():
        shutil.rmtree(target)
    else:
        target.unlink(missing_ok=True)


def _fingerprint(path: Path) -> str:
    digest = hashlib.sha256()
    if not path.exists() and not path.is_symlink():
        return "missing"
    if path.is_symlink():
        digest.update(b"link:")
        digest.update(os.readlink(path).encode())
        return digest.hexdigest()
    if path.is_file():
        digest.update(b"file:")
        with path.open("rb") as handle:
            for block in iter(lambda: handle.read(1024 * 1024), b""):
                digest.update(block)
        return digest.hexdigest()
    digest.update(b"dir:")
    for child in sorted(path.rglob("*")):
        relative = child.relative_to(path).as_posix().encode()
        digest.update(relative)
        digest.update(_fingerprint(child).encode())
    return digest.hexdigest()


def _restore_snapshot_contents(source: Path, metadata: dict[str, Any]) -> list[str]:
    """Restore every record using staged siblings, then atomically replace targets."""
    restored: list[str] = []
    staged: list[tuple[Path | None, Path, bool]] = []
    try:
        for record in metadata["paths"]:
            target = Path(record["source"])
            archived = source / "files" / str(target).lstrip("/")
            if record.get("present"):
                if not archived.exists() and not archived.is_symlink():
                    raise ControlError(f"snapshot archive is missing {target}")
                target.parent.mkdir(parents=True, exist_ok=True)
                temporary = Path(tempfile.mkdtemp(prefix=f".yesko-restore-{target.name}-", dir=target.parent))
                staged_path = temporary / target.name
                if archived.is_dir() and not archived.is_symlink():
                    shutil.copytree(archived, staged_path, symlinks=True)
                else:
                    shutil.copy2(archived, staged_path, follow_symlinks=False)
                staged.append((temporary, target, True))
            else:
                staged.append((None, target, False))
        for temporary, target, present in staged:
            _remove_target(target)
            if present:
                os.replace(temporary / target.name, target)
                shutil.rmtree(temporary, ignore_errors=True)
            restored.append(str(target))
        return restored
    finally:
        for temporary, _, _ in staged:
            if temporary is not None:
                shutil.rmtree(temporary, ignore_errors=True)


def _verify_snapshot_contents(source: Path, metadata: dict[str, Any]) -> bool:
    for record in metadata["paths"]:
        target = Path(record["source"])
        archived = source / "files" / str(target).lstrip("/")
        if record.get("present"):
            if _fingerprint(target) != _fingerprint(archived):
                return False
        elif target.exists() or target.is_symlink():
            return False
    return True


def rollback(snapshot: str | None = None) -> dict[str, Any]:
    source = _resolve_snapshot(snapshot)
    metadata = _read_snapshot(source)

    # Preserve the exact current state before replacing any target. If this fails,
    # rollback aborts without changing the system.
    safety_snapshot = create_snapshot()

    try:
        restored = _restore_snapshot_contents(source, metadata)
        if not _verify_snapshot_contents(source, metadata):
            raise ControlError("restored files did not match the selected snapshot")
    except Exception as error:
        try:
            _restore_snapshot_contents(safety_snapshot, _read_snapshot(safety_snapshot))
        except Exception as recovery_error:
            raise ControlError(f"rollback failed and safety recovery also failed: {error}; {recovery_error}") from error
        raise ControlError(f"rollback failed; safety snapshot restored: {error}") from error
    return {
        "ok": True,
        "action": "rollback",
        "state": "success",
        "snapshot": str(source),
        "safety_snapshot": str(safety_snapshot),
        "restored": restored,
        "recovery_state": "restored_and_verified",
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
