#!/usr/bin/env python3
"""Verify archive safety, manifest checksums, package structure, and optional tests."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import stat
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

ROOT_NAME = "YESKO-CONTROL-CENTER"
FORBIDDEN_PARTS = {".git", "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".venv", "venv", "node_modules", "checkpoints"}
FORBIDDEN_SUFFIXES = {".pyc", ".pyo"}


def digest(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def run(command: list[str], cwd: Path) -> dict[str, object]:
    completed = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, check=False)
    return {"command": command, "returncode": completed.returncode, "output": completed.stdout[-12000:]}


def extract_with_permissions(archive: zipfile.ZipFile, destination: Path) -> None:
    """Extract safely and restore Unix permission bits recorded in the ZIP.

    Python's ZipFile.extractall() intentionally does not restore executable bits,
    so release verification must apply the archived Unix mode before running the
    extracted launchers and tests. Archive paths are validated before this call.
    """
    archive.extractall(destination)
    for info in archive.infolist():
        mode = (info.external_attr >> 16) & 0o7777
        if not mode or info.is_dir():
            continue
        extracted = destination / PurePosixPath(info.filename)
        if extracted.is_file():
            os.chmod(extracted, mode)


def verify(zip_path: Path, run_tests: bool = False) -> dict[str, object]:
    errors: list[str] = []
    checks: list[dict[str, object]] = []
    with zipfile.ZipFile(zip_path) as archive:
        corrupt = archive.testzip()
        if corrupt:
            errors.append(f"corrupt member: {corrupt}")
        names = archive.namelist()
        if len(names) != len(set(names)):
            errors.append("duplicate archive member")
        for name in names:
            pure = PurePosixPath(name)
            if pure.is_absolute() or ".." in pure.parts:
                errors.append(f"unsafe archive path: {name}")
            if not pure.parts or pure.parts[0] != ROOT_NAME:
                errors.append(f"unexpected archive root: {name}")
            if any(part in FORBIDDEN_PARTS for part in pure.parts) or pure.suffix in FORBIDDEN_SUFFIXES:
                errors.append(f"forbidden cache/build member: {name}")
            if pure.name == "yesko-auth-broker" and "libexec" in pure.parts:
                errors.append("compiled authentication broker must not ship")
            if pure.suffix.lower() == ".zip" and pure.name != zip_path.name:
                errors.append(f"nested ZIP is not allowed: {name}")

        with tempfile.TemporaryDirectory(prefix="yesko-release-verify-") as temp:
            extract_with_permissions(archive, Path(temp))
            root = Path(temp) / ROOT_NAME
            manifest_path = root / "RELEASE_MANIFEST.json"
            if not manifest_path.is_file():
                errors.append("missing RELEASE_MANIFEST.json")
            else:
                manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
                for item in manifest.get("files", []):
                    path = root / item["path"]
                    if not path.is_file():
                        errors.append(f"manifest file missing: {item['path']}")
                    elif path.stat().st_size != item["size"] or digest(path) != item["sha256"]:
                        errors.append(f"manifest mismatch: {item['path']}")
            for required in (
                "README.md", "CHECKSUMS.sha256", "docs/yesko-ui/FINAL_IMPLEMENTATION_REPORT.md",
                "docs/yesko-ui/REQUIREMENT_COMPLIANCE_MATRIX.md", "docs/yesko-ui/INSTALL_AND_RUN.md",
                "docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md", "docs/yesko-ui/task-reports/TASK_17_RESULT.md",
            ):
                if not (root / required).is_file():
                    errors.append(f"missing release document: {required}")
            for n in range(1, 18):
                if not (root / f"docs/yesko-ui/task-reports/TASK_{n:02d}_RESULT.md").is_file():
                    errors.append(f"missing task report {n:02d}")

            tool_commands = [
                [sys.executable, "tools/validate_package.py", "--json"],
                [sys.executable, "tools/validate_qml_source.py"],
                [sys.executable, "tools/validate_qml_imports.py"],
                [sys.executable, "tools/validate_yesko_assets.py"],
            ]
            if run_tests:
                tool_commands.append([sys.executable, "-m", "unittest", "discover", "-s", "tests", "-v"])
            for command in tool_commands:
                result = run(command, root)
                checks.append(result)
                if result["returncode"] != 0:
                    errors.append(f"command failed: {' '.join(command)}")

    return {
        "ok": not errors,
        "zip": str(zip_path),
        "zipSize": zip_path.stat().st_size,
        "zipSha256": digest(zip_path),
        "errors": errors,
        "checks": checks,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("zip")
    parser.add_argument("--run-tests", action="store_true")
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    result = verify(Path(args.zip).resolve(), args.run_tests)
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f"release verification: {'PASS' if result['ok'] else 'FAIL'}")
        print(f"sha256: {result['zipSha256']}")
        for error in result["errors"]:
            print(f"error: {error}", file=sys.stderr)
        for check in result["checks"]:
            print(f"{check['returncode']}: {' '.join(check['command'])}")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
