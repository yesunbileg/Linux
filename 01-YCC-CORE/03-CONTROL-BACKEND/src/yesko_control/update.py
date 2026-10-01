"""Caelestia overlay, snapshot, update, and rollback orchestration."""

from __future__ import annotations

from contextlib import contextmanager

import hashlib
import json
import os
import shutil
import signal
import subprocess
import tempfile
import tarfile
import time
from pathlib import Path, PurePosixPath
from typing import Any, Iterator

from .config import auth_broker_path, command_path, integration_path, load_manifest, project_root, workspace_root
from .core import integration_check
from .errors import ControlError
from .process import atomic_write_text, redact, utc_now


IMPORT_BLOCK = '// YESKO_CONTROL_CENTER_IMPORT_BEGIN\nimport "modules/yesko"\n// YESKO_CONTROL_CENTER_IMPORT_END'
INSTANCE_BLOCK = "// YESKO_CONTROL_CENTER_BEGIN\n    YeskoIntegration {}\n    // YESKO_CONTROL_CENTER_END"
HYPR_BLOCK = """# YESKO_CONTROL_CENTER_BEGIN
bind = , XF86Calculator, global, caelestia:yesko
bind = Super, XF86Calculator, exec, ~/.local/bin/yesko-win-calc
# YESKO_CONTROL_CENTER_END"""
HYPR_LUA_BLOCK = '''-- YESKO_CONTROL_CENTER_BEGIN
hl.bind("XF86Calculator", hl.dsp.global("caelestia:yesko"))
hl.bind("SUPER + XF86Calculator", hl.dsp.exec_cmd("~/.local/bin/yesko-win-calc"))
-- YESKO_CONTROL_CENTER_END'''
LEGACY_CALCULATOR_BIND = 'hl.bind("XF86Calculator", hl.dsp.exec_cmd("~/.local/bin/yesko-win-calc"))'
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
    atomic_write_text(path, text.rstrip() + "\n")


def _patch_hypr(path: Path) -> None:
    if not path.is_file():
        raise ControlError(f"Hyprland keybind file was not found: {path}")
    text = path.read_text(encoding="utf-8")
    text = _replace_block(text, HYPR_BLOCK, "# YESKO_CONTROL_CENTER_BEGIN", "# YESKO_CONTROL_CENTER_END")
    if HYPR_BLOCK not in text:
        text = text.rstrip() + "\n\n" + HYPR_BLOCK + "\n"
    atomic_write_text(path, text)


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
    atomic_write_text(path, text.rstrip() + "\n")


def _remove_legacy_calculator_bind(path: Path) -> None:
    if not path.is_file():
        return
    text = path.read_text(encoding="utf-8")
    lines = [line for line in text.splitlines() if line.strip() != LEGACY_CALCULATOR_BIND]
    updated = "\n".join(lines).rstrip() + "\n"
    if updated != text:
        atomic_write_text(path, updated)


def _install_overlay(source: Path, target: Path) -> None:
    if not (source / "YeskoIntegration.qml").is_file():
        raise ControlError(f"YESKO QML source is incomplete: {source}")
    if target.is_symlink() or (target.exists() and not target.is_dir()):
        raise ControlError(f"YESKO QML target must be a managed directory: {target}")
    target.parent.mkdir(parents=True, exist_ok=True)
    transaction = Path(tempfile.mkdtemp(prefix=".yesko-overlay.", dir=target.parent))
    staged = transaction / "staged"
    previous = transaction / "previous"
    moved_previous = False
    try:
        shutil.copytree(source, staged)
        if target.exists():
            os.replace(target, previous)
            moved_previous = True
        try:
            os.replace(staged, target)
        except Exception:
            if moved_previous and not target.exists():
                os.replace(previous, target)
            raise
    finally:
        shutil.rmtree(transaction, ignore_errors=True)


def _block_patch_ready(text: str, begin: str, end: str, anchor: str) -> bool:
    has_begin = begin in text
    has_end = end in text
    if has_begin != has_end:
        return False
    return (has_begin and has_end) or anchor in text


def _shell_patch_compatible(path: Path) -> bool:
    if not path.is_file():
        return False
    text = path.read_text(encoding="utf-8")
    return _block_patch_ready(
        text,
        "// YESKO_CONTROL_CENTER_IMPORT_BEGIN",
        "// YESKO_CONTROL_CENTER_IMPORT_END",
        'import "modules/lock"',
    ) and _block_patch_ready(
        text,
        "// YESKO_CONTROL_CENTER_BEGIN",
        "// YESKO_CONTROL_CENTER_END",
        "    BatteryMonitor {}",
    )


def _preflight_root(shell_root: Path, *, qml_source: Path | None = None) -> dict[str, Any]:
    manifest = load_manifest()
    source = qml_source or (project_root() / manifest["integration"]["qml_source"])
    required = {rel: (shell_root / rel).is_file() for rel in manifest["caelestia"]["required_qml"]}
    checks = {
        "project_overlay": (source / "YeskoIntegration.qml").is_file(),
        "shell_patch": _shell_patch_compatible(shell_root / "shell.qml"),
        **required,
    }
    ok = all(checks.values())
    return {
        "ok": ok,
        "module": "updates",
        "action": "check",
        "state": "ready" if ok else "incompatible",
        "summary": "Caelestia compatibility check passed." if ok else "Caelestia compatibility needs attention.",
        "checks": checks,
        "minimum_shell": manifest["caelestia"]["minimum_shell"],
    }


def prepare_shell_tree(shell_root: Path, *, qml_source: Path | None = None) -> dict[str, Any]:
    """Apply the canonical YESKO QML layer to a preflighted shell tree."""
    check = _preflight_root(shell_root, qml_source=qml_source)
    if not check["ok"]:
        raise ControlError(f"shell tree is incompatible: {check['checks']}")
    manifest = load_manifest()
    source = qml_source or (project_root() / manifest["integration"]["qml_source"])
    _install_overlay(source, shell_root / "modules" / "yesko")
    _patch_shell(shell_root / "shell.qml")
    return _preflight_root(shell_root, qml_source=source)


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


def _compiler_define(name: str, path: str) -> str:
    escaped = path.replace("\\", "\\\\").replace('"', '\\"')
    return f'-D{name}="{escaped}"'


def _compile_broker() -> Path:
    """Build the broker outside the source tree and install it atomically."""
    source = project_root() / "src" / "native" / "yesko-auth-broker.c"
    output = auth_broker_path()
    compiler = shutil.which("cc") or shutil.which("gcc") or shutil.which("clang")
    if not compiler:
        raise ControlError("a C compiler is required to build the authentication broker")
    if not source.is_file():
        raise ControlError(f"authentication broker source is missing: {source}")
    dependency_paths: dict[str, str] = {}
    for command_name in ("battery", "dns"):
        dependency = Path(command_path(command_name))
        if not dependency.is_file() or not os.access(dependency, os.X_OK):
            raise ControlError(f"required privileged command is unavailable: {command_name}")
        dependency_paths[command_name] = str(dependency.resolve())
    output.parent.mkdir(parents=True, exist_ok=True)
    output.parent.chmod(0o700)
    fd, temporary_name = tempfile.mkstemp(prefix=f".{output.name}.", dir=output.parent)
    os.close(fd)
    temporary = Path(temporary_name)
    result = subprocess.run(
        [
            compiler,
            "-std=c11",
            "-O2",
            "-D_POSIX_C_SOURCE=200809L",
            _compiler_define("YESKO_BATTERY_TOOL", dependency_paths["battery"]),
            _compiler_define("YESKO_DNS_TOOL", dependency_paths["dns"]),
            "-Wall",
            "-Wextra",
            "-Werror",
            str(source),
            "-o",
            str(temporary),
        ],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        check=False,
    )
    if result.returncode:
        temporary.unlink(missing_ok=True)
        raise ControlError(f"authentication broker build failed: {redact(result.stderr.strip())}")
    temporary.chmod(0o700)
    os.replace(temporary, output)
    return output


def _secure_local_data() -> None:
    data = project_root() / "data"
    if data.is_symlink():
        raise ControlError("project data directory must not be a symbolic link")
    data.mkdir(parents=True, exist_ok=True)
    data.chmod(0o700)
    for path in data.glob("*.json"):
        if path.is_file() and not path.is_symlink():
            path.chmod(0o600)


def _install_link(path: Path, target: Path, label: str) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    if path.exists() and not path.is_symlink():
        if path.resolve() == target.resolve():
            return
        raise ControlError(f"{label} path exists and is not managed by YESKO: {path}")
    if path.is_symlink() and path.resolve() == target.resolve():
        return
    path.unlink(missing_ok=True)
    path.symlink_to(target)


def _validate_link_target(path: Path, target: Path, label: str) -> None:
    if path.exists() and not path.is_symlink() and path.resolve() != target.resolve():
        raise ControlError(f"{label} path exists and is not managed by YESKO: {path}")


def reapply() -> dict[str, Any]:
    manifest = load_manifest()
    shell = Path(os.path.expanduser(manifest["integration"]["shell"]))
    hypr = Path(os.path.expanduser(manifest["integration"]["hyprland"]))
    hypr_lua = Path(os.path.expanduser(manifest["integration"]["hyprland_lua"]))
    hypr_user_lua = Path(os.path.expanduser(manifest["integration"]["hyprland_user_lua"]))
    launcher = integration_path("launcher")
    project_link = integration_path("project_link")
    _validate_link_target(launcher, project_root() / "bin" / "yesko-control", "launcher")
    _validate_link_target(project_link, workspace_root(), "project link")
    check = preflight()
    if not check["ok"]:
        raise ControlError(f"current shell is incompatible: {check['checks']}")
    # Validate and build the native dependency before touching live desktop
    # configuration. A compiler/dependency failure therefore leaves QML and
    # keybind files unchanged.
    broker = _compile_broker()
    stock_media = _restore_stock_media_lyrics(manifest, shell.parent)
    prepared = prepare_shell_tree(shell.parent)
    _patch_hypr(hypr)
    _patch_hypr_lua(hypr_lua)
    _remove_legacy_calculator_bind(hypr_user_lua)
    _secure_local_data()
    _install_link(launcher, project_root() / "bin" / "yesko-control", "launcher")
    _install_link(project_link, workspace_root(), "project link")
    result = integration_check()
    if not result["ok"]:
        raise ControlError(f"integration verification failed: {result['checks']}")
    return {
        "ok": True,
        "module": "updates",
        "action": "reapply",
        "state": "success",
        "compatibility": result,
        "shell_preflight": prepared,
        "auth_broker": str(broker),
        "stock_media": stock_media,
        "updated_at": utc_now(),
    }


def preflight() -> dict[str, Any]:
    manifest = load_manifest()
    shell_root = Path(os.path.expanduser(manifest["integration"]["shell"])).parent
    return _preflight_root(shell_root)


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


def _snapshot_member(source: Path) -> str:
    return "files/" + str(source).lstrip("/")


def _snapshot_records_are_complete(source: Path, metadata: dict[str, Any]) -> bool:
    records = metadata.get("paths")
    schema = metadata.get("schema")
    if schema not in {1, 2, 3} or not isinstance(records, list):
        return False

    if schema == 3:
        payload = source / "payload.tar.gz"
        if not payload.is_file():
            return False
        try:
            with tarfile.open(payload, "r:gz") as archive:
                members = set(archive.getnames())
        except (OSError, tarfile.TarError):
            return False

        for record in records:
            if not isinstance(record, dict) or not isinstance(record.get("source"), str):
                return False
            if record.get("present") and _snapshot_member(Path(record["source"])) not in members:
                return False
        return True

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
    destination.mkdir(parents=True)

    copied: list[dict[str, Any]] = []
    categories: dict[str, list[str]] = {}
    paths = os.environ.get("YESKO_SNAPSHOT_PATHS_JSON")
    configured = json.loads(paths) if paths else load_manifest()["snapshot"]["paths"]
    if not isinstance(configured, list) or not all(isinstance(item, str) for item in configured):
        raise ControlError("snapshot paths must be a JSON string list")

    sources: list[Path] = []
    for raw in configured:
        expanded = Path(os.path.expanduser(raw))
        source = (project_root() / expanded if not expanded.is_absolute() else expanded).resolve()
        present = source.exists() or source.is_symlink()
        record = {"source": str(source), "present": present}
        copied.append(record)

        try:
            source.relative_to(project_root())
            project_owned = True
        except ValueError:
            project_owned = False

        category = (
            "hyprland_caelestia"
            if ".config/hypr" in str(source)
            or ".config/quickshell/caelestia" in str(source)
            or ".config/caelestia" in str(source)
            else "yesko_runtime"
            if project_owned or ".config/systemd/user" in str(source)
            else "integration"
        )
        categories.setdefault(category, []).append(str(source))

        if present:
            sources.append(source)

    payload = destination / "payload.tar.gz"
    try:
        with tarfile.open(payload, "w:gz", dereference=False) as archive:
            for source in sources:
                archive.add(source, arcname=_snapshot_member(source), recursive=True)
    except Exception:
        shutil.rmtree(destination, ignore_errors=True)
        raise

    size_bytes = payload.stat().st_size
    metadata = {
        "schema": 3,
        "created_at": utc_now(),
        "paths": copied,
        "categories": categories,
        "category_summary": {key: len(value) for key, value in categories.items()},
        "size_bytes": size_bytes,
        "storage": "inert-tar-gzip-v1",
        "complete": True,
    }
    atomic_write_text(destination / "snapshot.json", json.dumps(metadata, indent=2) + "\n", mode=0o600)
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


@contextmanager
def _snapshot_files(source: Path, metadata: dict[str, Any]):
    if metadata.get("schema") != 3:
        yield source / "files"
        return

    payload = source / "payload.tar.gz"
    temporary = Path(tempfile.mkdtemp(prefix="yesko-snapshot-extract-"))
    try:
        with tarfile.open(payload, "r:gz") as archive:
            for member in archive.getmembers():
                member_path = PurePosixPath(member.name)
                if (
                    member_path.is_absolute()
                    or ".." in member_path.parts
                    or not member_path.parts
                    or member_path.parts[0] != "files"
                ):
                    raise ControlError(f"snapshot payload contains an unsafe member: {member.name}")
            archive.extractall(temporary, filter="fully_trusted")
        yield temporary / "files"
    finally:
        shutil.rmtree(temporary, ignore_errors=True)


def _restore_snapshot_contents(
    source: Path,
    metadata: dict[str, Any],
    files_root: Path | None = None,
) -> list[str]:
    """Restore every record using staged siblings, then atomically replace targets."""
    archived_root = files_root if files_root is not None else source / "files"
    restored: list[str] = []
    staged: list[tuple[Path | None, Path, bool]] = []
    try:
        for record in metadata["paths"]:
            target = Path(record["source"])
            archived = archived_root / str(target).lstrip("/")
            if record.get("present"):
                if not archived.exists() and not archived.is_symlink():
                    raise ControlError(f"snapshot archive is missing {target}")
                target.parent.mkdir(parents=True, exist_ok=True)
                temporary = Path(
                    tempfile.mkdtemp(prefix=f".yesko-restore-{target.name}-", dir=target.parent)
                )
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


def _verify_snapshot_contents(
    source: Path,
    metadata: dict[str, Any],
    files_root: Path | None = None,
) -> bool:
    archived_root = files_root if files_root is not None else source / "files"
    for record in metadata["paths"]:
        target = Path(record["source"])
        archived = archived_root / str(target).lstrip("/")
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
        with _snapshot_files(source, metadata) as files_root:
            restored = _restore_snapshot_contents(source, metadata, files_root)
            if not _verify_snapshot_contents(source, metadata, files_root):
                raise ControlError("restored files did not match the selected snapshot")
    except Exception as error:
        try:
            safety_metadata = _read_snapshot(safety_snapshot)
            with _snapshot_files(safety_snapshot, safety_metadata) as files_root:
                _restore_snapshot_contents(safety_snapshot, safety_metadata, files_root)
        except Exception as recovery_error:
            raise ControlError(f"rollback failed and safety recovery also failed: {error}; {recovery_error}") from error
        raise ControlError(f"rollback failed; safety snapshot restored: {error}") from error
    return {
        "ok": True,
        "module": "updates",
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
    broker = auth_broker_path()
    if not os.access(broker, os.X_OK):
        raise ControlError("authentication broker is unavailable")
    result = subprocess.run([str(broker), "updates", "authorize"], stdin=None, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, text=True, check=False, timeout=125)
    if result.returncode:
        raise ControlError(redact(result.stderr.strip()) or "authentication failed")


def _wallpaper_step(action: str, *, no_restart: bool = False) -> dict[str, Any]:
    command = [command_path("wallpaper"), action]
    environment = os.environ.copy()
    if no_restart:
        environment["YESKO_NO_RESTART"] = "1"
    try:
        result = subprocess.run(
            command,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            check=False,
            timeout=180,
            env=environment,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        return {"ok": False, "output": redact(str(error)), "exit_code": None}
    return {
        "ok": result.returncode == 0,
        "output": redact(result.stdout.strip()),
        "exit_code": result.returncode,
    }


def run_update(*, auth_stdin: bool) -> Iterator[dict[str, Any]]:
    if not auth_stdin and os.environ.get("YESKO_SKIP_AUTH") != "1":
        raise ControlError("update requires --auth-stdin")
    _authenticate_update()
    yield {"ok": True, "event": "progress", "stage": "authentication", "state": "success", "message": "Authorization accepted"}
    snapshot = create_snapshot()
    yield {"ok": True, "event": "progress", "stage": "snapshot", "state": "success", "message": str(snapshot)}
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

    rebuild_check = _wallpaper_step("--check")
    if not rebuild_check["ok"]:
        yield {
            "ok": False,
            "event": "finished",
            "stage": "stock-to-local-rebuild-check",
            "state": "incompatible",
            "detail": rebuild_check,
            "rollback_available": True,
            "snapshot": str(snapshot),
        }
        return
    yield {
        "ok": True,
        "event": "progress",
        "stage": "stock-to-local-rebuild-check",
        "state": "success",
        "detail": rebuild_check,
    }

    rebuilt = _wallpaper_step("--apply", no_restart=True)
    if not rebuilt["ok"]:
        yield {
            "ok": False,
            "event": "finished",
            "stage": "stock-to-local-rebuild",
            "state": "error",
            "detail": rebuilt,
            "rollback_available": True,
            "snapshot": str(snapshot),
        }
        return
    yield {
        "ok": True,
        "event": "progress",
        "stage": "stock-to-local-rebuild",
        "state": "success",
        "detail": rebuilt,
    }

    check = preflight()
    if not check["ok"]:
        yield {
            "ok": False,
            "event": "finished",
            "stage": "preflight",
            "state": "incompatible",
            "detail": check,
            "rollback_available": True,
            "snapshot": str(snapshot),
        }
        return
    yield {"ok": True, "event": "progress", "stage": "preflight", "state": "success", "message": "Current target is compatible"}

    try:
        reapplied = reapply()
    except ControlError as error:
        yield {"ok": False, "event": "finished", "stage": "reapply", "state": "error", "error": str(error), "rollback_available": True, "snapshot": str(snapshot)}
        return
    yield {"ok": True, "event": "progress", "stage": "reapply", "state": "success", "detail": reapplied}
    verify = integration_check()
    yield {"ok": verify["ok"], "event": "finished", "stage": "verify", "state": "success" if verify["ok"] else "error",
           "detail": verify, "rollback_available": not verify["ok"], "snapshot": str(snapshot), "updated_at": utc_now()}
