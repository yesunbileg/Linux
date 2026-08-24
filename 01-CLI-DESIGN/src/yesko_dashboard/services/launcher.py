"""Subprocess and environment boundary for Dashboard-owned launch actions."""

from __future__ import annotations

import os
import subprocess
import sys

try:
    from ..errors import DashboardError
    from ..paths import PROJECT_ROOT
except ImportError:
    from errors import DashboardError  # type: ignore[no-redef]
    from paths import PROJECT_ROOT  # type: ignore[no-redef]


def tool_env() -> dict[str, str]:
    env = os.environ.copy()
    env["TERMINAL_DASHBOARD"] = "1"
    source_path = str(PROJECT_ROOT / "src")
    existing_pythonpath = env.get("PYTHONPATH")
    env["PYTHONPATH"] = (
        source_path
        if not existing_pythonpath
        else source_path + os.pathsep + existing_pythonpath
    )
    return env


def run_tool(
    command: list[str],
    *,
    env: dict[str, str] | None = None,
    check: bool = False,
) -> int:
    try:
        result = subprocess.run(command, env=env, check=False)
    except OSError as error:
        print(f"DASHBOARD: could not run {command[0]}: {error}", file=sys.stderr)
        return 127

    if check and result.returncode:
        raise DashboardError(
            f"Command failed with exit code {result.returncode}: {' '.join(command)}"
        )
    return result.returncode


def run_captured(
    command: list[str],
    *,
    env: dict[str, str] | None = None,
) -> tuple[int, list[str]]:
    try:
        result = subprocess.run(
            command,
            env=env,
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
    except OSError as error:
        return 127, [f"DASHBOARD: could not run {command[0]}: {error}"]
    return result.returncode, result.stdout.splitlines()


def exec_command(command: list[str], *, env: dict[str, str] | None = None) -> int:
    if not command:
        return 1

    executable = command[0]
    try:
        os.execvpe(executable, command, env or os.environ.copy())
    except OSError as error:
        print(f"DASHBOARD: could not run {executable}: {error}", file=sys.stderr)
        return 127
