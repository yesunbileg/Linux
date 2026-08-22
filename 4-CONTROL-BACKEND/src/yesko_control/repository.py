"""Allowlisted Git status, history, commit, and push operations."""

from __future__ import annotations

import os
from pathlib import Path
from typing import Any

from .config import repository_root
from .errors import ControlError
from .process import run_command, utc_now


COMMITTABLE_UNTRACKED_PREFIXES = (
    "bin/",
    "docs/",
    "patches/",
    "qml/",
    "src/",
    "tests/",
    "tools/",
)
COMMITTABLE_UNTRACKED_FILES = {
    ".editorconfig",
    ".gitignore",
    "Makefile",
    "README.md",
    "SECURITY.md",
    "data/README.md",
    "manifest.json",
}


def _is_local_data(path: str) -> bool:
    """Keep runtime data out of Git without hiding its tracked documentation."""
    return path.startswith("data/") and path.endswith((".json", ".json.backup"))


def _git_status_entries(root: Path) -> list[dict[str, str]]:
    result = run_command(["git", "-C", str(root), "status", "--short", "--untracked-files=all"], timeout=15)
    if not result.ok:
        raise ControlError(result.output or "Git status failed")
    entries: list[dict[str, str]] = []
    for line in result.stdout.splitlines():
        if len(line) >= 3:
            entries.append({"code": line[:2], "path": line[3:], "label": line[3:]})
    return entries


def _git_history(root: Path, limit: int = 30) -> list[dict[str, str]]:
    result = run_command(
        [
            "git",
            "-C",
            str(root),
            "log",
            f"-n{max(1, min(limit, 100))}",
            "--date=iso-strict",
            "--format=%H%x1f%h%x1f%an%x1f%ad%x1f%s",
        ],
        timeout=15,
    )
    if not result.ok:
        raise ControlError(result.output or "Git history could not be read")
    history: list[dict[str, str]] = []
    for line in result.stdout.splitlines():
        parts = line.split("\x1f", 4)
        if len(parts) == 5:
            commit, short, author, date, message = parts
            history.append({"commit": commit, "short": short, "author": author, "date": date, "message": message})
    return history


def repository_status() -> dict[str, Any]:
    root = repository_root()
    all_entries = _git_status_entries(root)
    excluded_entries = [entry for entry in all_entries if _is_local_data(entry["path"])]
    status_entries = [entry for entry in all_entries if not _is_local_data(entry["path"])]
    branch_result = run_command(["git", "-C", str(root), "branch", "--show-current"], timeout=10)
    head_result = run_command(["git", "-C", str(root), "rev-parse", "--short", "HEAD"], timeout=10)
    remote_result = run_command(["git", "-C", str(root), "remote", "get-url", "origin"], timeout=10)
    upstream_result = run_command(
        ["git", "-C", str(root), "rev-list", "--left-right", "--count", "HEAD...@{upstream}"],
        timeout=10,
    )
    ahead = behind = 0
    if upstream_result.ok:
        values = upstream_result.stdout.split()
        if len(values) == 2:
            ahead, behind = int(values[0]), int(values[1])
    return {
        "ok": True,
        "module": "repository",
        "action": "status",
        "state": "ready",
        "health": "pass",
        "root": str(root),
        "branch": branch_result.stdout.strip() or "detached",
        "head": head_result.stdout.strip(),
        "remote": remote_result.stdout.strip(),
        "changes": status_entries,
        "excluded_local_files": [entry["path"] for entry in excluded_entries],
        "dirty": bool(status_entries),
        "ahead": ahead,
        "behind": behind,
        "commits": _git_history(root),
        "updated_at": utc_now(),
    }


def commit_changes(message: str, *, push: bool) -> dict[str, Any]:
    clean_message = " ".join(str(message or "").split()).strip()
    if not clean_message:
        raise ControlError("commit message cannot be empty")
    if len(clean_message) > 200:
        raise ControlError("commit message must be 200 characters or fewer")
    root = repository_root()
    staged = run_command(
        [
            "git", "-C", str(root), "add", "-u", "--", ".",
            ":(exclude,glob)data/*.json",
            ":(exclude,glob)data/*.json.backup",
        ],
        timeout=30,
    )
    if not staged.ok:
        raise ControlError(staged.output or "Git could not stage tracked changes")
    data_readme = root / "data" / "README.md"
    if data_readme.is_file():
        documented = run_command(["git", "-C", str(root), "add", "--", "data/README.md"], timeout=30)
        if not documented.ok:
            raise ControlError(documented.output or "Git could not stage data/README.md")
    for entry in _git_status_entries(root):
        if not entry["code"].startswith("??"):
            continue
        path = entry["path"]
        if path in COMMITTABLE_UNTRACKED_FILES or path.startswith(COMMITTABLE_UNTRACKED_PREFIXES):
            added = run_command(["git", "-C", str(root), "add", "--", path], timeout=30)
            if not added.ok:
                raise ControlError(added.output or f"Git could not stage {path}")
    check = run_command(["git", "-C", str(root), "diff", "--cached", "--check"], timeout=15)
    if not check.ok:
        raise ControlError(check.output or "Staged changes contain whitespace errors")
    if run_command(["git", "-C", str(root), "diff", "--cached", "--quiet"], timeout=15).ok:
        raise ControlError("There are no source changes ready to commit")
    committed = run_command(["git", "-C", str(root), "commit", "-m", clean_message], timeout=60)
    if not committed.ok:
        raise ControlError(committed.output or "Git commit failed")
    commit_id = run_command(["git", "-C", str(root), "rev-parse", "HEAD"], timeout=10).stdout.strip()
    if not push:
        return {
            "ok": True,
            "module": "repository",
            "action": "commit",
            "state": "success",
            "commit": commit_id,
            "pushed": False,
            "output": "Commit created locally.",
            "updated_at": utc_now(),
        }
    pushed = run_command(
        ["git", "-C", str(root), "push", "origin", "HEAD"],
        timeout=120,
        env={**os.environ, "GIT_TERMINAL_PROMPT": "0"},
    )
    if not pushed.ok:
        return {
            "ok": False,
            "module": "repository",
            "action": "commit",
            "state": "error",
            "commit": commit_id,
            "pushed": False,
            "error": "Commit created locally, but GitHub push failed: " + (pushed.output or "authentication or remote error"),
            "updated_at": utc_now(),
        }
    return {
        "ok": True,
        "module": "repository",
        "action": "commit",
        "state": "success",
        "commit": commit_id,
        "pushed": True,
        "output": "Commit created and pushed to GitHub.",
        "updated_at": utc_now(),
    }
