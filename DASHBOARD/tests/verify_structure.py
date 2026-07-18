#!/usr/bin/env python3
import ast
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKSPACE_ROOT = ROOT.parent

required_children = (
    "DASHBOARD",
    "TERMINAL-HOTKEYS",
    "TOUCHPAD-GESTURES",
    "YOUTUBE-DOWNLOADER",
    "BATTERY-CONTROL",
    "CANVAS-TREE-UPDATER",
    "SYSTEM-DOCTOR",
    "SYNCTHING-MANAGER",
)

for name in required_children:
    path = WORKSPACE_ROOT / name
    if not path.is_dir() or path.is_symlink():
        raise SystemExit(f"Missing physical workspace project: {path}")

for legacy_name in (
    "Text-Hotkeys",
    "YouTube-Downloader",
    "100%",
    "Canvas-Tree-Updater",
):
    if (WORKSPACE_ROOT / legacy_name).exists():
        raise SystemExit(f"Legacy workspace folder remains: {WORKSPACE_ROOT / legacy_name}")

if (WORKSPACE_ROOT / "modules").exists():
    raise SystemExit(f"Legacy modules directory must be absent: {WORKSPACE_ROOT / 'modules'}")

if (WORKSPACE_ROOT / "AI").exists():
    raise SystemExit("AI must remain a Dashboard portal, not a workspace project")

terminal_hotkeys = WORKSPACE_ROOT / "TERMINAL-HOTKEYS"
touchpad_gestures = WORKSPACE_ROOT / "TOUCHPAD-GESTURES"

required = (
    ROOT / "bin" / "yesko",
    ROOT / "src" / "yesko_dashboard" / "dashboard.py",
    ROOT / "src" / "yesko_dashboard" / "branding.py",
    ROOT / "tests" / "test_resize_reflow.py",
    ROOT / "assets" / "pet" / "source" / "sprite-sheet.png",
    terminal_hotkeys / "bin" / "thk",
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    touchpad_gestures / "bin" / "tpg",
    touchpad_gestures / "bin" / "touchpad-action",
    touchpad_gestures / "src" / "four_finger_tap.c",
    touchpad_gestures / "scripts" / "build-four-finger-tap",
    touchpad_gestures / "systemd" / "touchpad-four-finger-tap.service",
    touchpad_gestures / "config" / "runtime-templates" / "touchpad-enabled.conf",
    touchpad_gestures / "config" / "runtime-templates" / "touchpad-disabled.conf",
    touchpad_gestures / "config" / "runtime" / "touchpad-gestures.conf",
    touchpad_gestures / "config" / "runtime" / "four-finger-tap.conf",
    touchpad_gestures / "lib" / "touchpad_gestures.py",
    WORKSPACE_ROOT / "YOUTUBE-DOWNLOADER" / "bin" / "ytd",
    WORKSPACE_ROOT / "BATTERY-CONTROL" / "bin" / "bat",
    WORKSPACE_ROOT / "CANVAS-TREE-UPDATER" / "ctu",
    WORKSPACE_ROOT / "SYSTEM-DOCTOR" / "bin" / "doc",
    WORKSPACE_ROOT / "SYNCTHING-MANAGER" / "bin" / "syn",
    WORKSPACE_ROOT / "SYNCTHING-MANAGER" / "src" / "syn.py",
)

pet_pose_names = (
    "idle",
    "shy",
    "sitting",
    "wave",
    "side",
    "celebrate",
    "cry",
    "heart",
    "question",
    "sleep",
)

required += tuple(
    ROOT / "assets" / "pet" / "poses" / f"{name}.png"
    for name in pet_pose_names
)

for path in required:
    if not path.is_file():
        raise SystemExit(f"Missing project file: {path}")

for path in (
    ROOT / "src" / "yesko_dashboard" / "dashboard.py",
    ROOT / "src" / "yesko_dashboard" / "branding.py",
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    touchpad_gestures / "lib" / "touchpad_gestures.py",
    WORKSPACE_ROOT / "YOUTUBE-DOWNLOADER" / "bin" / "ytd",
    WORKSPACE_ROOT / "SYSTEM-DOCTOR" / "bin" / "doc",
    WORKSPACE_ROOT / "SYNCTHING-MANAGER" / "src" / "syn.py",
):
    source = path.read_text(encoding="utf-8")
    tree = ast.parse(source)
    compile(tree, str(path), "exec")

hotkey = (terminal_hotkeys / "lib" / "yesko" / "hotkey.py").read_text(
    encoding="utf-8"
)
installer = (ROOT / "scripts" / "install.sh").read_text(encoding="utf-8")

if "touchpad" in hotkey.lower():
    raise SystemExit("TERMINAL-HOTKEYS still owns touchpad behavior")

if 'TOUCHPAD_CONFIG="$WORKSPACE_ROOT/TOUCHPAD-GESTURES/config/runtime/' not in installer:
    raise SystemExit("Installer must use the project touchpad runtime state")

dashboard = (ROOT / "src" / "yesko_dashboard" / "dashboard.py").read_text(
    encoding="utf-8"
)
branding = (ROOT / "src" / "yesko_dashboard" / "branding.py").read_text(
    encoding="utf-8"
)

for token in (
    "TERMINAL-DASHBOARD",
    "TERMINAL-HOTKEYS",
    "TOUCHPAD-GESTURES",
    "YOUTUBE-DOWNLOADER",
    "BATTERY-CONTROL",
    "CANVAS-TREE-UPDATER",
    "SYSTEM-DOCTOR",
    "SYNCTHING-MANAGER",
    "Terminal Name",
    "PORTAL",
    "D Doctor",
    "Description",
    "Manage touchpad gestures",
    '"thk"',
    '"tpg"',
    '"ytd"',
    '"bat"',
    '"ctu"',
    '"doc"',
    '"syn"',
):
    if token not in dashboard:
        raise SystemExit(f"Missing Dashboard route: {token}")

for legacy in ("Terminal HK", "YouTube Downloader", "Battery Charge", "Obsidian Canvas"):
    if legacy in dashboard:
        raise SystemExit(f"Legacy Dashboard label remains: {legacy}")

if "MODULES_DIR" in dashboard:
    raise SystemExit("Dashboard still uses the legacy modules architecture")

for component_source in (
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    touchpad_gestures / "lib" / "touchpad_gestures.py",
    WORKSPACE_ROOT / "YOUTUBE-DOWNLOADER" / "bin" / "ytd",
    WORKSPACE_ROOT / "SYNCTHING-MANAGER" / "src" / "syn.py",
):
    if "yesko_dashboard.branding" not in component_source.read_text(encoding="utf-8"):
        raise SystemExit(f"Component does not reuse Dashboard branding: {component_source}")

four_finger_tap = (touchpad_gestures / "src" / "four_finger_tap.c").read_text(
    encoding="utf-8"
)
for token in (
    "MAX_TAP_NS",
    "ABS_MT_SLOT",
    "four-finger-tap",
    "four-finger-tap.conf",
    "--capture",
    "poll(",
):
    if token not in four_finger_tap:
        raise SystemExit(f"Missing four-finger tap behavior: {token}")

if "PET_FRAMES" in dashboard or "PET_GLYPHS" in dashboard:
    raise SystemExit("Dashboard still contains the legacy ANSI pet")

for token in (
    "PET_MENU_POSES",
    "SIGWINCH",
    "truncate_ansi",
    "AI_PORTAL_OPTIONS",
    '"CODEX"',
    '"CODEX-1"',
    '"GEMINI"',
    '"HERMES"',
    '"codex"',
    '"codex1"',
    '"gemini"',
    '"hermes"',
):
    if token not in dashboard:
        raise SystemExit(f"Missing event-driven Kitty pet integration: {token}")

for token in ("kitten", "icat", "YESKO_PET_DISABLE", "KittyPet"):
    if token not in branding:
        raise SystemExit(f"Missing shared Kitty branding integration: {token}")

print("PASS: TERMINAL-DASHBOARD sibling project structure")
print("PASS: legacy workspace folders absent")
print("PASS: project-local touchpad runtime state")
print("PASS: canonical Dashboard names and CLI commands")
print("PASS: event-driven Kitty PNG pet assets")
print("PASS: AI is a four-route Dashboard portal without a project folder")
