#!/usr/bin/env python3
"""Static YESKO QML import/registry/reference validation without a Qt runtime.

This validates repository-local import structure and concrete file references. External
Qt, Quickshell, Caelestia, and `qs.components` modules are reported but not claimed
as runtime-resolved in this container.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
QML_ROOT = ROOT / "qml" / "yesko"
LOCAL_MODULE_PREFIX = "qs.modules.yesko"
EXTERNAL_PREFIXES = ("Qt", "Quickshell", "Caelestia", "qs.components", "qs.services", "qs.modules.nexus")
IMPORT_RE = re.compile(r"^\s*import\s+([^\s]+)(?:\s+[^\s]+)?(?:\s+as\s+\w+)?\s*$")
PAGE_COMPONENT_RE = re.compile(r"^        Component\s*\{\s*([A-Z][A-Za-z0-9_]*)\s*\{", re.M)
ASSET_RE = re.compile(r"(?:source|maskSource)\s*:\s*(?:Qt\.resolvedUrl\()?\s*[\"']([^\"']+)[\"']")


def local_module_path(module: str) -> Path:
    suffix = module[len(LOCAL_MODULE_PREFIX):].lstrip(".")
    return QML_ROOT.joinpath(*suffix.split(".")) if suffix else QML_ROOT


def validate() -> dict[str, object]:
    errors: list[str] = []
    warnings: list[str] = []
    external: set[str] = set()
    local_imports: set[str] = set()
    qml_files = sorted(QML_ROOT.rglob("*.qml"))
    file_text = {path: path.read_text(encoding="utf-8") for path in qml_files}

    if not qml_files:
        errors.append("No QML files found under qml/yesko")

    for path in qml_files:
        text = file_text[path]
        if "/mnt/work/" in text:
            errors.append(f"{path.relative_to(ROOT)}: machine-specific /mnt/work path is not allowed in runtime QML")
        for line_no, line in enumerate(text.splitlines(), 1):
            match = IMPORT_RE.match(line)
            if not match:
                continue
            module = match.group(1)
            if module.startswith(LOCAL_MODULE_PREFIX):
                local_imports.add(module)
                target = local_module_path(module)
                if not target.is_dir():
                    errors.append(f"{path.relative_to(ROOT)}:{line_no}: missing local module directory {target.relative_to(ROOT)}")
            elif module.startswith(EXTERNAL_PREFIXES):
                external.add(module)
            elif module.startswith(".") or module.startswith('"'):
                # String imports are uncommon here; Qt runtime resolves them. Keep visible.
                warnings.append(f"{path.relative_to(ROOT)}:{line_no}: unverified string/relative import {module}")
            else:
                external.add(module)

        for asset in ASSET_RE.findall(text):
            if asset.startswith(("image://", "file://", "qrc:/", "http://", "https://")):
                continue
            candidate = (path.parent / asset).resolve()
            try:
                candidate.relative_to(ROOT.resolve())
            except ValueError:
                warnings.append(f"{path.relative_to(ROOT)}: asset path escapes repository: {asset}")
                continue
            if not candidate.exists():
                errors.append(f"{path.relative_to(ROOT)}: missing asset reference {asset}")

    registry = QML_ROOT / "PageCompRegistry.qml"
    pages_dir = QML_ROOT / "pages"
    registry_pages: list[str] = []
    if not registry.exists():
        errors.append("Missing PageCompRegistry.qml")
    else:
        registry_text = registry.read_text(encoding="utf-8")
        registry_pages = PAGE_COMPONENT_RE.findall(registry_text)
        page_registry_text = (QML_ROOT / "PageRegistry.qml").read_text(encoding="utf-8") if (QML_ROOT / "PageRegistry.qml").exists() else ""
        expected_count = len(re.findall(r'category\s*:\s*"', page_registry_text))
        if len(registry_pages) != expected_count:
            errors.append(f"PageCompRegistry must contain {expected_count} top-level components, found {len(registry_pages)}: {registry_pages}")
        wrappers = {"SettingsStack"}
        for component in registry_pages:
            if component in wrappers:
                continue
            expected = pages_dir / f"{component}.qml"
            if not expected.exists():
                errors.append(f"Registry component has no page file: {component}")

    page_registry = QML_ROOT / "PageRegistry.qml"
    if page_registry.exists():
        page_registry_text = page_registry.read_text(encoding="utf-8").split("readonly property list<var> commands", 1)[0]
        labels = re.findall(r'label\s*:\s*"([^"]+)"', page_registry_text)
        expected_labels = [
            "Media", "Input", "Hotkeys", "Power", "DNS Protection", "Syncthing",
            "Screen to Text", "Commits", "Others",
        ]
        if labels != expected_labels:
            errors.append(f"PageRegistry labels/order mismatch: {labels}")
    else:
        errors.append("Missing PageRegistry.qml")

    required_roots = [
        "Backend.qml", "ControlCenter.qml", "NavPane.qml", "Pages.qml",
        "YeskoIntegration.qml", "YeskoWindow.qml", "WindowFactory.qml",
        "PageCompRegistry.qml", "PageRegistry.qml",
    ]
    for name in required_roots:
        if not (QML_ROOT / name).exists():
            errors.append(f"Missing QML root: {name}")

    orphan_files: list[str] = []
    external_entrypoints = {"YeskoIntegration"}
    for path, text in file_text.items():
        type_name = path.stem
        if type_name in external_entrypoints:
            continue
        referenced = any(
            other != path and re.search(rf"\b{re.escape(type_name)}\b", other_text)
            for other, other_text in file_text.items()
        )
        if not referenced:
            orphan_files.append(str(path.relative_to(ROOT)))
    if orphan_files:
        errors.append("Orphan QML files are not reachable from the runtime graph: " + ", ".join(orphan_files))

    return {
        "ok": not errors,
        "qmlFileCount": len(qml_files),
        "localImports": sorted(local_imports),
        "externalImportsNotRuntimeResolved": sorted(external),
        "registryPages": registry_pages,
        "orphanQmlFiles": orphan_files,
        "errors": errors,
        "warnings": warnings,
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    result = validate()
    if args.json:
        print(json.dumps(result, indent=2))
    else:
        print(f"validated {result['qmlFileCount']} QML files and {len(result['localImports'])} local imports")
        for warning in result["warnings"]:
            print(f"warning: {warning}")
        for error in result["errors"]:
            print(f"error: {error}", file=sys.stderr)
        print("external Qt/Quickshell/Caelestia imports require live runtime validation")
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())
