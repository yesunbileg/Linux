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

mkdir -p "$HOME/.local/bin" "$THUNAR_DIR" "$THUNAR_DIR/.ycc-backups"

STAMP="$(date +%Y%m%d-%H%M%S)"

[[ -f "$UCA" ]] &&
    cp -a "$UCA" "$THUNAR_DIR/.ycc-backups/uca.xml.$STAMP"

[[ -f "$ACCELS" ]] &&
    cp -a "$ACCELS" "$THUNAR_DIR/.ycc-backups/accels.scm.$STAMP"

install -m 0755 "$SOURCE" "$RUNTIME"

python3 - "$UCA" "$ACCELS" "$RUNTIME" <<'PY'
import re
import sys
import time
import xml.etree.ElementTree as ET
from pathlib import Path

uca = Path(sys.argv[1])
accels = Path(sys.argv[2])
runtime = Path(sys.argv[3])

if uca.exists():
    tree = ET.parse(uca)
    root = tree.getroot()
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
put("command", f"{runtime} %d -- %F")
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
tree.write(uca, encoding="UTF-8", xml_declaration=True)

action_path = f"<Actions>/ThunarActions/uca-action-{uid}"
shortcut = "<Primary><Shift>c"

lines = accels.read_text(errors="replace").splitlines() if accels.exists() else []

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

lines = [line for line in lines if action_path not in line]
lines.append(f'(gtk_accel_path "{action_path}" "{shortcut}")')

accels.write_text("\n".join(lines) + "\n")
PY

thunar -q 2>/dev/null || true
(thunar --daemon >/dev/null 2>&1 &)

echo "PASS: Thunar Copy Location runtime applied"
echo "HOTKEY: Ctrl+Shift+C"
