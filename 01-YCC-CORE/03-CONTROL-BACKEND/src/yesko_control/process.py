"""Safe process execution and atomic file helpers."""

from __future__ import annotations

import json
import os
import re
import subprocess
import tempfile
import time
import signal
import fcntl
import threading
from contextlib import contextmanager
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Iterable, Mapping


def utc_now() -> str:
    return datetime.now(timezone.utc).isoformat(timespec="seconds")


_locks = threading.local()


@contextmanager
def resource_lock(name: str):
    key = (os.getpid(), name)
    held = getattr(_locks, "held", set())
    if key in held:
        yield
        return
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}")) / "yesko-control"
    runtime.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (runtime / (name + ".lock")).open("a") as handle:
        fcntl.flock(handle, fcntl.LOCK_EX)
        _locks.held = held | {key}
        try:
            yield
        finally:
            _locks.held = held


OUTPUT_LIMIT = 128 * 1024


def bounded_text(value: str) -> str:
    return value if len(value) <= OUTPUT_LIMIT else "[earlier output omitted]\n" + value[-OUTPUT_LIMIT:]


def atomic_write_text(path: Path, text: str, *, mode: int | None = None) -> None:
    """Write text through a sibling temporary file and atomically replace."""
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary_name = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temporary = Path(temporary_name)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as handle:
            handle.write(text)
            handle.flush()
            os.fsync(handle.fileno())
        if mode is not None:
            temporary.chmod(mode)
        elif path.exists():
            temporary.chmod(path.stat().st_mode & 0o777)
        os.replace(temporary, path)
    finally:
        temporary.unlink(missing_ok=True)


def atomic_json(path: Path, payload: Mapping[str, Any]) -> None:
    atomic_write_text(path, json.dumps(payload, ensure_ascii=False, indent=2) + "\n", mode=0o600)


_REDACTIONS = (
    re.compile(r"(?i)(password|passwd|passphrase)\s*[:=]\s*\S+"),
    re.compile(r"(?i)(sudo\s+-S\s+)(\S+)"),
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


def run_command(
    command: list[str],
    *,
    timeout: float = 15,
    stdin: Any = subprocess.DEVNULL,
    input_text: str | None = None,
    secrets: Iterable[str] = (),
    env: Mapping[str, str] | None = None,
) -> CommandResult:
    started = time.monotonic()
    try:
        with tempfile.TemporaryFile() as stdout, tempfile.TemporaryFile() as stderr:
            process = subprocess.Popen(
            command,
            stdin=stdin if input_text is None else subprocess.PIPE,
            stdout=stdout,
            stderr=stderr,
            text=True,
            start_new_session=True,
            env=dict(env) if env is not None else None,
            )
            timed_out = False
            try:
                process.communicate(input=input_text, timeout=timeout)
            except subprocess.TimeoutExpired:
                timed_out = True
                try:
                    os.killpg(process.pid, signal.SIGKILL)
                except ProcessLookupError:
                    pass
                process.communicate()
            def tail(handle):
                size = handle.tell()
                handle.seek(max(0, size - OUTPUT_LIMIT))
                return ("[earlier output omitted]\n" if size > OUTPUT_LIMIT else "") + handle.read(OUTPUT_LIMIT).decode(errors="replace")
            return CommandResult(124 if timed_out else process.returncode,
                redact(tail(stdout), secrets),
                f"timed out after {timeout:g}s" if timed_out else redact(tail(stderr), secrets),
                round((time.monotonic() - started) * 1000))
    except FileNotFoundError:
        return CommandResult(127, "", f"command not found: {command[0]}", 0)
    except subprocess.TimeoutExpired as error:
        output = error.stdout.decode(errors="replace") if isinstance(error.stdout, bytes) else (error.stdout or "")
        return CommandResult(124, redact(output, secrets), f"timed out after {timeout:g}s", round(timeout * 1000))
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
