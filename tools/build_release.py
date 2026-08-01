#!/usr/bin/env python3
"""Build a clean, checksummed YESKO Control Center release ZIP."""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import shutil
import stat
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ROOT_NAME = "YESKO-CONTROL-CENTER"
EXCLUDED_DIRS = {".git", "__pycache__", ".pytest_cache", ".mypy_cache", ".ruff_cache", ".venv", "venv", "node_modules", "checkpoints"}
EXCLUDED_SUFFIXES = {".pyc", ".pyo"}
EXCLUDED_FILES = {"libexec/yesko-auth-broker", "YESKO-CONTROL-CENTER-FINAL.zip"}


def should_include(rel: Path) -> bool:
    if any(part in EXCLUDED_DIRS for part in rel.parts):
        return False
    if rel.suffix in EXCLUDED_SUFFIXES:
        return False
    if rel.as_posix() in EXCLUDED_FILES:
        return False
    if rel.parts and rel.parts[0] == "artifacts":
        return False
    if rel.parts and rel.parts[0] == "runtime" and rel.name != ".gitkeep":
        return False
    return True


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest()


def build(root: Path, staging_parent: Path, output: Path) -> dict[str, object]:
    staging_root = staging_parent / ROOT_NAME
    if staging_root.exists():
        shutil.rmtree(staging_root)
    staging_root.mkdir(parents=True)

    copied: list[str] = []
    for source in sorted(root.rglob("*")):
        if not source.is_file():
            continue
        rel = source.relative_to(root)
        if not should_include(rel):
            continue
        target = staging_root / rel
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
        copied.append(rel.as_posix())

    entries = []
    for path in sorted(staging_root.rglob("*")):
        if path.is_file() and path.name not in {"RELEASE_MANIFEST.json", "CHECKSUMS.sha256"}:
            rel = path.relative_to(staging_root).as_posix()
            entries.append({"path": rel, "size": path.stat().st_size, "sha256": sha256(path)})
    manifest = {
        "schema": 1,
        "name": "YESKO Control Center Final",
        "root": ROOT_NAME,
        "fileCount": len(entries),
        "files": entries,
        "exclusions": {
            "directories": sorted(EXCLUDED_DIRS),
            "compiledBroker": True,
            "runtimeGeneratedFiles": True,
            "nestedCheckpoints": True,
        },
    }
    (staging_root / "RELEASE_MANIFEST.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
    checks = [f"{item['sha256']}  {item['path']}" for item in entries]
    (staging_root / "CHECKSUMS.sha256").write_text("\n".join(checks) + "\n", encoding="utf-8")

    output.parent.mkdir(parents=True, exist_ok=True)
    if output.exists():
        output.unlink()
    with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        for path in sorted(staging_root.rglob("*")):
            if not path.is_file():
                continue
            arcname = f"{ROOT_NAME}/{path.relative_to(staging_root).as_posix()}"
            info = zipfile.ZipInfo.from_file(path, arcname)
            # Ensure executable source launchers preserve Unix mode.
            mode = path.stat().st_mode
            info.external_attr = (mode & 0xFFFF) << 16
            with path.open("rb") as handle:
                archive.writestr(info, handle.read(), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)

    return {
        "output": str(output),
        "staging": str(staging_root),
        "fileCount": len(list(staging_root.rglob("*"))) - len(list(p for p in staging_root.rglob("*") if p.is_dir())),
        "zipSize": output.stat().st_size,
        "zipSha256": sha256(output),
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--root", default=str(ROOT))
    parser.add_argument("--staging-parent", default="/mnt/data/YESKO-CONTROL-CENTER-RELEASE-STAGING")
    parser.add_argument("--output", default="/mnt/data/YESKO-CONTROL-CENTER-FINAL.zip")
    args = parser.parse_args()
    result = build(Path(args.root).resolve(), Path(args.staging_parent).resolve(), Path(args.output).resolve())
    print(json.dumps(result, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
