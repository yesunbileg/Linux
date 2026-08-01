#!/usr/bin/env python3
"""Conservative static QML component reachability analysis.

The report is evidence for cleanup, not proof by itself: dynamic runtime loading and
external imports can make a zero-reference file intentional. Task 17 must inspect
candidates before deletion.
"""
from __future__ import annotations

import argparse
import json
import re
from collections import defaultdict, deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
QML_ROOT = ROOT / "qml" / "yesko"
COMPONENT_DIRS = (QML_ROOT, QML_ROOT / "components", QML_ROOT / "pages", QML_ROOT / "visuals", QML_ROOT / "design")
ENTRY_NAMES = {
    "YeskoIntegration", "YeskoWindow", "WindowFactory", "ControlCenter", "Backend",
    "Pages", "PageRegistry", "PageCompRegistry", "CommandRegistry", "NavPane",
}
PREVIEW_NAMES = {"AssetPreview", "ComponentPreview", "DesignPreview"}
INTENTIONALLY_RETAINED = {
    "AuthSheet": "Reusable embedded authentication-sheet variant required by the shared component contract.",
    "ConfirmSheet": "Reusable embedded confirmation-sheet variant required by the shared component contract.",
    "FocusRing": "Reusable focus primitive retained for external/custom component composition.",
    "ResponsiveGrid": "Development/design-system grid primitive used by ComponentPreview.",
}
TYPE_USE_TEMPLATE = r"\b{0}\s*(?:\{{|\.)"


def analyse() -> dict[str, object]:
    files: dict[str, Path] = {}
    duplicates: dict[str, list[str]] = defaultdict(list)
    for directory in COMPONENT_DIRS:
        if not directory.is_dir():
            continue
        for path in directory.glob("*.qml"):
            duplicates[path.stem].append(path.relative_to(ROOT).as_posix())
            files.setdefault(path.stem, path)

    graph: dict[str, set[str]] = {name: set() for name in files}
    reference_sites: dict[str, list[str]] = defaultdict(list)
    for owner, path in files.items():
        text = path.read_text(encoding="utf-8")
        for target in files:
            if target == owner:
                continue
            if re.search(TYPE_USE_TEMPLATE.format(re.escape(target)), text):
                graph[owner].add(target)
                reference_sites[target].append(path.relative_to(ROOT).as_posix())

    reachable: set[str] = set()
    queue = deque(name for name in ENTRY_NAMES if name in files)
    while queue:
        name = queue.popleft()
        if name in reachable:
            continue
        reachable.add(name)
        queue.extend(sorted(graph.get(name, ())))

    retained = sorted(set(files) & set(INTENTIONALLY_RETAINED))
    unreachable = sorted(set(files) - reachable - PREVIEW_NAMES - set(INTENTIONALLY_RETAINED))
    preview = sorted(set(files) & PREVIEW_NAMES)
    zero_references = sorted(name for name in files if name not in ENTRY_NAMES and not reference_sites.get(name))
    candidates = []
    for name in unreachable:
        path = files[name]
        candidates.append({
            "component": name,
            "path": path.relative_to(ROOT).as_posix(),
            "directReferences": sorted(set(reference_sites.get(name, []))),
            "classification": "legacy-or-unused-candidate",
            "deletionProof": False,
        })

    return {
        "componentCount": len(files),
        "entryComponents": sorted(ENTRY_NAMES & set(files)),
        "reachableCount": len(reachable),
        "reachable": sorted(reachable),
        "previewHarnesses": preview,
        "intentionallyRetained": [
            {"component": name, "path": files[name].relative_to(ROOT).as_posix(), "reason": INTENTIONALLY_RETAINED[name]}
            for name in retained
        ],
        "unreachableCandidates": candidates,
        "zeroReferenceComponents": zero_references,
        "duplicateComponentNames": {k: v for k, v in duplicates.items() if len(v) > 1},
        "note": "Static evidence only. Inspect dynamic loading and external consumers before deletion.",
    }


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--json", action="store_true")
    parser.add_argument("--output")
    args = parser.parse_args()
    result = analyse()
    text = json.dumps(result, indent=2)
    if args.output:
        Path(args.output).write_text(text + "\n", encoding="utf-8")
    if args.json or not args.output:
        print(text)
    print(f"analysed {result['componentCount']} components; {len(result['unreachableCandidates'])} cleanup candidates")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
