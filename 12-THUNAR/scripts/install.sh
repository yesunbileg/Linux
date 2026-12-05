#!/usr/bin/env bash
set -euo pipefail

FEATURE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE="$FEATURE_DIR/bin/thunar-copy-location"
RUNTIME="$HOME/.local/bin/thunar-copy-location"
THUNAR_DIR="$HOME/.config/Thunar"
UCA="$THUNAR_DIR/uca.xml"
ACCELS="$THUNAR_DIR/accels.scm"

command -v python3 >/dev/null || {
    echo "FAIL: python3 is required" >&2
    exit 1
}

command -v wl-copy >/dev/null || {
    echo "FAIL: wl-copy is required" >&2
    exit 1
}

python3 - "$UCA" "$ACCELS" "$RUNTIME" "$SOURCE" <<'PYTHON'
import os
import re
import shlex
import stat
import sys
import tempfile
import time
import xml.etree.ElementTree as ET
from pathlib import Path

uca, accels, runtime, source = map(Path, sys.argv[1:])
targets = (uca, accels, runtime)
for target_path in targets:
    if target_path.is_symlink() or (target_path.exists() and not target_path.is_file()):
        raise SystemExit(f"FAIL: not a regular installer destination: {target_path}")
before = {path: (path.read_bytes(), stat.S_IMODE(path.stat().st_mode))
          for path in targets if path.exists()}

if uca.exists():
    root = ET.fromstring(before[uca][0])
    if root.tag != "actions":
        raise SystemExit("FAIL: expected an actions root in Thunar uca.xml")
    tree = ET.ElementTree(root)
else:
    root = ET.Element("actions")
    tree = ET.ElementTree(root)

target = None

for action in root.findall("action"):
    if action.findtext("name", "") == "Copy Location":
        target = action
        break

if target is None:
    target = ET.SubElement(root, "action")
    uid = f"{time.time_ns()}-1"
else:
    uid = target.findtext("unique-id", "") or f"{time.time_ns()}-1"

def put(tag, value):
    node = target.find(tag)
    if node is None:
        node = ET.SubElement(target, tag)
    node.text = value

put("icon", "edit-copy")
put("name", "Copy Location")
put("submenu", "")
put("unique-id", uid)
put("command", f"{shlex.quote(str(runtime))} %d -- %F")
put(
    "description",
    "Copy selected item path, or current folder path when nothing is selected",
)
put("range", "*")
put("patterns", "*")

for tag in (
    "directories",
    "audio-files",
    "image-files",
    "other-files",
    "text-files",
    "video-files",
):
    for old in target.findall(tag):
        target.remove(old)
    ET.SubElement(target, tag)

ET.indent(tree, space="  ")
uca_bytes = ET.tostring(root, encoding="UTF-8", xml_declaration=True)

action_path = f"<Actions>/ThunarActions/uca-action-{uid}"
shortcut = "<Primary><Shift>c"

lines = before[accels][0].decode("utf-8").splitlines() if accels in before else []

rx = re.compile(r'^\s*\(gtk_accel_path\s+"([^"]+)"\s+"([^"]*)"\)')

for line in lines:
    if line.lstrip().startswith(";"):
        continue

    match = rx.match(line)

    if (
        match
        and match.group(2) == shortcut
        and match.group(1) != action_path
    ):
        raise SystemExit(
            "FAIL: Ctrl+Shift+C is already assigned to another Thunar action: "
            + match.group(1)
        )

lines = [line for line in lines
         if not ((match := rx.match(line)) and match.group(1) == action_path)]
lines.append(f'(gtk_accel_path "{action_path}" "{shortcut}")')

accel_bytes = ("\n".join(lines) + "\n").encode("utf-8")


def stage(path, payload, mode):
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, filename = tempfile.mkstemp(prefix=".ycc-thunar-", dir=path.parent)
    staged = Path(filename)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(payload)
            os.fchmod(handle.fileno(), mode)
            handle.flush()
            os.fsync(handle.fileno())
    except BaseException:
        staged.unlink(missing_ok=True)
        raise
    return staged


prepared = {}
undo = {}
applied = []
preserve_undo = set()
try:
    for path, payload, fallback in (
        (runtime, source.read_bytes(), 0o755),
        (uca, uca_bytes, 0o600),
        (accels, accel_bytes, 0o600),
    ):
        old = before.get(path)
        mode = 0o755 if path == runtime else old[1] if old else fallback
        prepared[path] = stage(path, payload, mode)
        if old:
            undo[path] = stage(path, *old)
    # No destination is modified before both configs and all temporary
    # replacement files are ready. Backups retain the pre-install bytes.
    stamp = time.time_ns()
    for path in (uca, accels):
        if path in before:
            backup = path.parent / ".ycc-backups" / f"{path.name}.{stamp}"
            backup_stage = stage(backup, *before[path])
            try:
                os.replace(backup_stage, backup)
            finally:
                backup_stage.unlink(missing_ok=True)
    for path in prepared:
        os.replace(prepared[path], path)
        applied.append(path)
except BaseException:
    for path in reversed(applied):
        try:
            if path in undo:
                os.replace(undo[path], path)
            else:
                path.unlink()
        except OSError as error:
            if path in undo:
                preserve_undo.add(undo[path])
            print(f"FAIL: could not restore {path} from {undo.get(path)}: {error}", file=sys.stderr)
    raise
finally:
    for path in (*prepared.values(), *undo.values()):
        if path not in preserve_undo:
            path.unlink(missing_ok=True)
PYTHON

thunar -q 2>/dev/null || true
(thunar --daemon >/dev/null 2>&1 &)

echo "PASS: Thunar Copy Location runtime applied"
echo "HOTKEY: Ctrl+Shift+C"
