#!/usr/bin/env python3
"""Validate a YESKO Control Center source/release tree without installing it."""
from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

REQUIRED = [
    "README.md", "manifest.json", "bin/yesko-control", "libexec/yesko-auth-broker.c",
    "src/yesko_control/__init__.py", "src/yesko_control/core.py", "src/yesko_control/cli.py",
    "src/yesko_control/update.py", "qml/yesko/YeskoIntegration.qml",
    "qml/yesko/ControlCenter.qml", "qml/yesko/PageRegistry.qml", "qml/yesko/PageCompRegistry.qml",
]
FORBIDDEN_PARTS = {"__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".venv", "venv", "node_modules"}
SECRET_PATTERNS = [
    re.compile(r"(^|/)(\.env|id_rsa|id_ed25519)$"),
    re.compile(r"(^|/).*(token|secret|password).*(\.txt|\.json|\.key)$", re.I),
]


def validate(root: Path) -> dict[str, object]:
    errors: list[str] = []
    warnings: list[str] = []
    for rel in REQUIRED:
        if not (root / rel).exists():
            errors.append(f"missing required file: {rel}")

    manifest_path = root / "manifest.json"
    manifest = None
    if manifest_path.exists():
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
        except Exception as exc:
            errors.append(f"invalid manifest.json: {exc}")
        else:
            for key in ("schema", "name", "version", "caelestia", "integration", "commands", "snapshot"):
                if key not in manifest:
                    errors.append(f"manifest missing key: {key}")
            if manifest.get("name") != "YESKO Control Center":
                warnings.append(f"unexpected manifest name: {manifest.get('name')!r}")

    bin_path = root / "bin/yesko-control"
    if bin_path.exists():
        first = bin_path.read_text(encoding="utf-8").splitlines()[0] if bin_path.stat().st_size else ""
        if not first.startswith("#!"):
            errors.append("bin/yesko-control has no shebang")
        if not os.access(bin_path, os.X_OK):
            warnings.append("bin/yesko-control is not executable in this source tree")

    forbidden: list[str] = []
    suspicious: list[str] = []
    for path in root.rglob("*"):
        if not path.is_file():
            continue
        rel = path.relative_to(root).as_posix()
        if any(part in FORBIDDEN_PARTS for part in path.relative_to(root).parts) or path.suffix in {".pyc", ".pyo"}:
            forbidden.append(rel)
        if any(pattern.search(rel) for pattern in SECRET_PATTERNS):
            suspicious.append(rel)
    if forbidden:
        warnings.append(f"source tree contains generated/cache files excluded from release: {len(forbidden)}")
    if suspicious:
        errors.extend(f"potential secret file: {item}" for item in suspicious)

    cli_result = None
    if bin_path.exists():
        env = os.environ.copy()
        env["YESKO_CONTROL_ROOT"] = str(root)
        completed = subprocess.run([sys.executable, str(bin_path), "--help"], cwd=root, env=env, text=True, capture_output=True)
        cli_result = {"returncode": completed.returncode, "stdout": completed.stdout[:2000], "stderr": completed.stderr[:2000]}
        if completed.returncode != 0:
            errors.append(f"CLI help failed with exit {completed.returncode}: {completed.stderr.strip()}")

    pages = sorted((root / "qml/yesko/pages").glob("*.qml")) if (root / "qml/yesko/pages").is_dir() else []
    svg = sorted((root / "qml/yesko/assets").rglob("*.svg")) if (root / "qml/yesko/assets").is_dir() else []
    tests = sorted((root / "tests").glob("test_*.py")) if (root / "tests").is_dir() else []
    if len(svg) < 1:
        errors.append("no SVG assets found")
    if len(tests) < 1:
        errors.append("no tests found")

    return {
        "ok": not errors,
        "root": str(root),
        "pageFileCount": len(pages),
        "svgCount": len(svg),
        "testFileCount": len(tests),
        "generatedFilesExcludedFromRelease": forbidden,
        "cliHelp": cli_result,
        "errors": errors,
        "warnings": warnings,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("root", nargs="?", default=str(ROOT))
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    result = validate(Path(args.root).resolve())
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f"package validation: {result['pageFileCount']} page files, {result['svgCount']} SVGs, {result['testFileCount']} tests")
        for item in result["warnings"]:
            print(f"warning: {item}")
        for item in result["errors"]:
            print(f"error: {item}", file=sys.stderr)
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
