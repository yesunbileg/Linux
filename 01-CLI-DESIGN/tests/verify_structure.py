#!/usr/bin/env python3
import ast
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKSPACE_ROOT = ROOT.parent

required_children = (
    "02-GUI-DESIGN",
    "04-CONTROL-BACKEND",
    "03-SCREEN-TO-TEXT",
    "08-SYNCTHING-MANAGER",
    "05-HOTKEY-TO-TEXT",
    "06-TOUCHPAD-GESTURES",
    "09-YOUTUBE-DOWNLOADER",
    "10-BATTERY-CONTROL",
    "11-SYSTEM-DOCTOR",
    "12-DNS-NETWORK-CONTROL",
    "13-CAELESTIA-CONTROL",
    "14-WALLPAPER-CONTROL",
    "15-CALCULATOR",
    "07-YESKO-RUNTIME",
)

for name in required_children:
    path = WORKSPACE_ROOT / name
    if not path.is_dir() or path.is_symlink():
        raise SystemExit(f"Missing physical workspace project: {path}")

for removed_name in (
    "9-CANVAS-TREE-UPDATER",
    "13-ZUGEER-ALIGN",
    "17-SUDO-SESSION-CONTROL",
):
    if (WORKSPACE_ROOT / removed_name).exists():
        raise SystemExit(f"Removed workspace project remains: {WORKSPACE_ROOT / removed_name}")

for legacy_name in (
    "Text-Hotkeys",
    "YouTube-Downloader",
    "100%",
):
    if (WORKSPACE_ROOT / legacy_name).exists():
        raise SystemExit(f"Legacy workspace folder remains: {WORKSPACE_ROOT / legacy_name}")

if (WORKSPACE_ROOT / "modules").exists():
    raise SystemExit(f"Legacy modules directory must be absent: {WORKSPACE_ROOT / 'modules'}")

if (WORKSPACE_ROOT / "AI").exists():
    raise SystemExit("AI must not be a workspace project")

terminal_hotkeys = WORKSPACE_ROOT / "05-HOTKEY-TO-TEXT"
screen_to_text = WORKSPACE_ROOT / "03-SCREEN-TO-TEXT"
touchpad_gestures = WORKSPACE_ROOT / "06-TOUCHPAD-GESTURES"
yesko_runtime = WORKSPACE_ROOT / "07-YESKO-RUNTIME"
caelestia_control = WORKSPACE_ROOT / "13-CAELESTIA-CONTROL"
calculator = WORKSPACE_ROOT / "15-CALCULATOR"
hotkey_snippets = terminal_hotkeys / "config" / "runtime" / "snippets"

required = (
    WORKSPACE_ROOT / "README.md",
    ROOT / "bin" / "yesko",
    ROOT / "src" / "yesko_dashboard" / "dashboard.py",
    ROOT / "src" / "yesko_dashboard" / "branding.py",
    ROOT / "src" / "yesko_dashboard" / "errors.py",
    ROOT / "src" / "yesko_dashboard" / "paths.py",
    ROOT / "src" / "yesko_dashboard" / "registry.py",
    ROOT / "src" / "yesko_dashboard" / "services" / "audio.py",
    ROOT / "src" / "yesko_dashboard" / "services" / "launcher.py",
    ROOT / "config" / "paths.json",
    ROOT / "config" / "tools.json",
    ROOT / "tests" / "test_resize_reflow.py",
    ROOT / "tests" / "test_doctor_loading_feedback.py",
    ROOT / "tests" / "test_caelestia_dashboard_route.py",
    ROOT / "tests" / "test_floating_lyrics_control.py",
    ROOT / "assets" / "pet" / "source" / "sprite-sheet.png",
    ROOT / "assets" / "audio" / "session.m4a",
    ROOT / "config" / "runtime" / "other-checklist.json",
    ROOT / "lib" / "hyprland-session.sh",
    screen_to_text / "bin" / "screen-to-text",
    screen_to_text / "README.md",
    yesko_runtime / "lib" / "hyprland-session.sh",
    yesko_runtime / "bin" / "capture-hyprland-session",
    yesko_runtime / "bin" / "yesko-hypr-ipc",
    yesko_runtime / "hypr" / "session-environment.lua",
    yesko_runtime / "scripts" / "build-hyprland-ipc",
    yesko_runtime / "src" / "hyprland_ipc.c",
    yesko_runtime / "src" / "hyprland_ipc.h",
    yesko_runtime / "src" / "yesko_hypr_ipc.c",
    terminal_hotkeys / "bin" / "thk",
    terminal_hotkeys / "bin" / "text-hotkey",
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    terminal_hotkeys / "hypr" / "text-hotkeys.lua",
    touchpad_gestures / "bin" / "tpg",
    touchpad_gestures / "bin" / "touchpad-action",
    touchpad_gestures / "src" / "four_finger_tap.c",
    touchpad_gestures / "scripts" / "build-four-finger-tap",
    touchpad_gestures / "systemd" / "touchpad-four-finger-tap.service",
    touchpad_gestures / "config" / "runtime-templates" / "touchpad-enabled.conf",
    touchpad_gestures / "config" / "runtime-templates" / "touchpad-disabled.conf",
    touchpad_gestures / "config" / "runtime" / "touchpad-gestures.conf",
    touchpad_gestures / "config" / "runtime-templates" / "touchpad-enabled.lua",
    touchpad_gestures / "config" / "runtime-templates" / "touchpad-disabled.lua",
    touchpad_gestures / "config" / "runtime" / "touchpad-gestures.lua",
    touchpad_gestures / "config" / "runtime" / "four-finger-tap.conf",
    touchpad_gestures / "lib" / "touchpad_gestures.py",
    WORKSPACE_ROOT / "09-YOUTUBE-DOWNLOADER" / "bin" / "ytd",
    WORKSPACE_ROOT / "10-BATTERY-CONTROL" / "bin" / "bat",
    WORKSPACE_ROOT / "11-SYSTEM-DOCTOR" / "bin" / "doc",
    WORKSPACE_ROOT / "12-DNS-NETWORK-CONTROL" / "bin" / "dnsctl",
    WORKSPACE_ROOT / "12-DNS-NETWORK-CONTROL" / "systemd" / "70-nextdns-primary.conf",
    WORKSPACE_ROOT / "14-WALLPAPER-CONTROL" / "bin" / "caelestia-reapply-wallpaper-loop",
    WORKSPACE_ROOT / "14-WALLPAPER-CONTROL" / "patches" / "caelestia-wallpaper-scroll-loop.patch",
    WORKSPACE_ROOT / "14-WALLPAPER-CONTROL" / "tests" / "test_wallpaper_control.sh",
    caelestia_control / "README.md",
    caelestia_control / "config" / "floating-lyrics.json",
    caelestia_control / "patches" / "caelestia-floating-lyrics.patch",
    calculator / "README.md",
    calculator / "CMakeLists.txt",
    calculator / "assets" / "yesko-win-calc.desktop",
    calculator / "src" / "main.cpp",
    calculator / "src" / "CalculatorEngine.hpp",
    calculator / "src" / "CalculatorEngine.cpp",
    calculator / "src" / "CurrencyConverter.hpp",
    calculator / "src" / "CurrencyConverter.cpp",
    calculator / "qml" / "Main.qml",
    calculator / "qml" / "windows" / "CalculatorWindow.qml",
    calculator / "qml" / "views" / "StandardView.qml",
    calculator / "qml" / "components" / "CalcButton.qml",
    calculator / "tests" / "test_calculator_engine.cpp",
    calculator / "docs" / "hardware-key-audit.md",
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

for obsolete in (
    calculator / "qml" / "modules" / "launcher" / "items" / "CalcItem.qml",
    calculator / "plugin" / "src" / "Caelestia" / "qalculator.hpp",
    calculator / "plugin" / "src" / "Caelestia" / "qalculator.cpp",
):
    if obsolete.exists():
        raise SystemExit(f"Obsolete qalc calculator source remains: {obsolete}")

if not hotkey_snippets.is_dir():
    raise SystemExit(f"Missing mutable hotkey snippet directory: {hotkey_snippets}")

if any(hotkey_snippets.glob("alt-[1-9].txt")):
    raise SystemExit("Numeric saved snippets must not replace Alt+1-9 clipboard history")

for path in (
    ROOT / "src" / "yesko_dashboard" / "dashboard.py",
    ROOT / "src" / "yesko_dashboard" / "branding.py",
    ROOT / "src" / "yesko_dashboard" / "paths.py",
    ROOT / "src" / "yesko_dashboard" / "registry.py",
    ROOT / "src" / "yesko_dashboard" / "services" / "audio.py",
    ROOT / "src" / "yesko_dashboard" / "services" / "launcher.py",
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    touchpad_gestures / "lib" / "touchpad_gestures.py",
    WORKSPACE_ROOT / "09-YOUTUBE-DOWNLOADER" / "bin" / "ytd",
    WORKSPACE_ROOT / "11-SYSTEM-DOCTOR" / "bin" / "doc",
):
    source = path.read_text(encoding="utf-8")
    tree = ast.parse(source)
    compile(tree, str(path), "exec")

hotkey = (terminal_hotkeys / "lib" / "yesko" / "hotkey.py").read_text(
    encoding="utf-8"
)
installer = (ROOT / "scripts" / "install.sh").read_text(encoding="utf-8")

if "touchpad" in hotkey.lower():
    raise SystemExit("HOTKEY-TO-TEXT still owns touchpad behavior")

for token in ("runtime_root", "text-hotkeys.lua", "hl.bind"):
    if token not in hotkey:
        raise SystemExit(f"HOTKEY-TO-TEXT is not project-local Lua runtime: {token}")

hotkey_runner = (terminal_hotkeys / "bin" / "text-hotkey").read_text(encoding="utf-8")
hotkey_lua = (terminal_hotkeys / "hypr" / "text-hotkeys.lua").read_text(encoding="utf-8")
if "/home/home/" in hotkey_lua or "/mnt/work/" in hotkey_lua:
    raise SystemExit("HOTKEY-TO-TEXT Lua bindings contain a machine-specific absolute path")
if '"$IPC_HELPER" action paste' not in hotkey_runner:
    raise SystemExit("HOTKEY-TO-TEXT runner does not use native paste dispatch")
for forbidden in ("hyprctl_paste_fallback", "hyprctl dispatch sendshortcut"):
    if forbidden in hotkey_runner:
        raise SystemExit(f"HOTKEY-TO-TEXT runner can double-dispatch paste: {forbidden}")
for token in (
    "history-",
    "history_line",
    "cliphist decode",
    "wait_for_history_events",
    "SESSION_HELPER",
    "yesko_load_hyprland_environment",
    "IPC_HELPER",
):
    if token not in hotkey_runner:
        raise SystemExit(f"HOTKEY-TO-TEXT runner lacks clipboard-history support: {token}")
session_helper = (yesko_runtime / "lib" / "hyprland-session.sh").read_text(
    encoding="utf-8"
)
for token in (
    "yesko_load_hyprland_environment",
    "yesko_runtime_error_log",
    "HYPRLAND_INSTANCE_SIGNATURE",
    "WAYLAND_DISPLAY",
    "YESKO_HYPRLAND_CONFIG_PROVIDER",
    "hotkey.log",
    "hyprland-session.env",
    "yesko_read_hyprland_cache",
):
    if token not in session_helper:
        raise SystemExit(f"Shared Hyprland session helper lacks {token}")

dashboard_session_shim = (ROOT / "lib" / "hyprland-session.sh").read_text(
    encoding="utf-8"
)
if "07-YESKO-RUNTIME/lib/hyprland-session.sh" not in dashboard_session_shim:
    raise SystemExit("Dashboard compatibility shim does not delegate to 07-YESKO-RUNTIME")
if "07-YESKO-RUNTIME/lib/hyprland-session.sh" not in hotkey_runner:
    raise SystemExit("HOTKEY-TO-TEXT does not use the shared session cache")

touchpad_action = (touchpad_gestures / "bin" / "touchpad-action").read_text(
    encoding="utf-8"
)
if '--action "$action"' not in touchpad_action or "hyprctl" in touchpad_action:
    raise SystemExit("Touchpad compatibility action does not delegate to native dispatch")

touchpad_reader = (touchpad_gestures / "src" / "four_finger_tap.c").read_text(
    encoding="utf-8"
)
for forbidden in ("fork()", "execl(", "waitpid("):
    if forbidden in touchpad_reader:
        raise SystemExit(f"Raw gesture hot path still creates a child process: {forbidden}")
if "yesko_hypr_action" not in touchpad_reader:
    raise SystemExit("Raw gesture reader does not dispatch through native Hyprland IPC")

for token in (
    "07-YESKO-RUNTIME",
    "session-environment.lua",
    "capture-hyprland-session",
    "build-hyprland-ipc",
):
    if token not in installer:
        raise SystemExit(f"Installer lacks shared runtime integration: {token}")

if 'TOUCHPAD_CONFIG="$WORKSPACE_ROOT/06-TOUCHPAD-GESTURES/config/runtime/' not in installer:
    raise SystemExit("Installer must use the project touchpad runtime state")

dashboard = (ROOT / "src" / "yesko_dashboard" / "dashboard.py").read_text(
    encoding="utf-8"
)
branding = (ROOT / "src" / "yesko_dashboard" / "branding.py").read_text(
    encoding="utf-8"
)
shared_ui = (ROOT / "src" / "yesko_dashboard" / "ui.py").read_text(
    encoding="utf-8"
)
path_config = json.loads((ROOT / "config" / "paths.json").read_text(encoding="utf-8"))
tool_registry = json.loads((ROOT / "config" / "tools.json").read_text(encoding="utf-8"))
tool_registry_source = (ROOT / "config" / "tools.json").read_text(encoding="utf-8")

if path_config["projects"]["yesko_runtime"] != "07-YESKO-RUNTIME":
    raise SystemExit("YESKO-RUNTIME is missing from the central path config")
if path_config["projects"]["caelestia_control"] != "13-CAELESTIA-CONTROL":
    raise SystemExit("CAELESTIA-CONTROL is missing from the central path config")
if path_config["projects"]["calculator"] != "15-CALCULATOR":
    raise SystemExit("CALCULATOR is missing from the central path config")
expected_routes = [
    "terminal_hotkeys",
    "touchpad_gestures",
    "youtube_downloader",
    "battery_control",
    "dns_network_control",
    "caelestia",
    "syncthing",
]
if [entry["route"] for entry in tool_registry] != expected_routes:
    raise SystemExit("Dashboard tool registry route order changed")

for token in (
    "TERMINAL-DASHBOARD",
    "HOTKEY-TO-TEXT",
    "TOUCHPAD-GESTURES",
    "YOUTUBE-DOWNLOADER",
    "BATTERY-CONTROL",
    "SYSTEM-DOCTOR",
    "DNS-NETWORK-CONTROL",
    "DNS_TOOL",
    "WALLPAPER_CONTROL_PROJECT",
    "WALLPAPER_TOOL",
    "FLOATING_LYRICS_STATE_PATH",
    "CAELESTIA",
    "FLOATING-LYRICS",
    "floating_lyrics_menu",
    "wallpaper_control_menu",
    "run_wallpaper_action",
    "OTHER",
    "OTHER_CHECKLIST_PATH",
    "PORTAL",
    "SYNCTHING_WEB_GUI",
    "table_section",
    "run_doctor",
):
    if token not in dashboard:
        raise SystemExit(f"Missing Dashboard route: {token}")

for token in (
    '"thk"',
    '"tpg"',
    '"ytd"',
    '"bat"',
    '"dnsctl"',
    '"web"',
):
    if token not in tool_registry_source:
        raise SystemExit(f"Missing central Dashboard tool entry: {token}")
if not path_config["tools"]["system_doctor"].endswith("/doc"):
    raise SystemExit("Missing central SYSTEM-DOCTOR path")
if not path_config["dashboard"]["other_checklist"].endswith(
    "/other-checklist.json"
):
    raise SystemExit("Missing central OTHER checklist path")
if path_config["dashboard"]["audio"] != "assets/audio/session.m4a":
    raise SystemExit("Dashboard audio is not packaged under assets/audio")

for token in ("Tool", "CLI", "Description", "nav_footer", "page_header"):
    if token not in shared_ui:
        raise SystemExit(f"Missing shared Dashboard UI element: {token}")

for legacy in ("Terminal HK", "YouTube Downloader", "Battery Charge"):
    if legacy in dashboard:
        raise SystemExit(f"Legacy Dashboard label remains: {legacy}")

if "MODULES_DIR" in dashboard:
    raise SystemExit("Dashboard still uses the legacy modules architecture")

for component_source in (
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    touchpad_gestures / "lib" / "touchpad_gestures.py",
    WORKSPACE_ROOT / "09-YOUTUBE-DOWNLOADER" / "bin" / "ytd",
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
):
    if token not in dashboard:
        raise SystemExit(f"Missing event-driven Kitty pet integration: {token}")

for token in ("kitten", "icat", "YESKO_PET_DISABLE", "KittyPet"):
    if token not in branding:
        raise SystemExit(f"Missing shared Kitty branding integration: {token}")

print("PASS: YESKO Control Center sibling project structure")
print("PASS: legacy workspace folders absent")
print("PASS: project-local touchpad runtime state")
print("PASS: canonical Dashboard names and CLI commands")
print("PASS: Syncthing is an external Web GUI portal")
print("PASS: event-driven Kitty PNG pet assets")
print("PASS: external Syncthing is the only Dashboard portal")
