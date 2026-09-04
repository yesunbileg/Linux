#!/usr/bin/env python3
import ast
import json
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
CORE_ROOT = ROOT.parent
WORKSPACE_ROOT = CORE_ROOT.parent

required_core_children = (
    "02-GUI-DESIGN",
    "03-CONTROL-BACKEND",
    "04-YESKO-RUNTIME",
    "05-SYSTEM-DOCTOR",
)
required_feature_children = (
    "02-SCREEN-TO-TEXT",
    "03-HOTKEY-TO-TEXT",
    "04-TOUCHPAD-GESTURES",
    "06-BATTERY-CONTROL",
    "07-WALLPAPER-CONTROL",
    "08-CALCULATOR",
    "09-MACRO-RECORDER",
    "13-TERMINA-HOTKEYS",
    "14-Y-EDITOR",
)

for name in required_core_children:
    path = CORE_ROOT / name
    if not path.is_dir() or path.is_symlink():
        raise SystemExit(f"Missing physical YCC core project: {path}")

for name in required_feature_children:
    path = WORKSPACE_ROOT / name
    if not path.is_dir() or path.is_symlink():
        raise SystemExit(f"Missing physical workspace project: {path}")

for removed_name in (
    "9-CANVAS-TREE-UPDATER",
    "13-ZUGEER-ALIGN",
    "17-SUDO-SESSION-CONTROL",
    "01-CLI-DESIGN",
    "02-GUI-DESIGN",
    "03-CONTROL-BACKEND",
    "04-YESKO-RUNTIME",
    "09-YOUTUBE-DOWNLOADER",
    "05-SYSTEM-DOCTOR",
    "06-DNS-NETWORK-CONTROL",
    "13-CAELESTIA-CONTROL",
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

terminal_hotkeys = WORKSPACE_ROOT / "03-HOTKEY-TO-TEXT"
screen_to_text = WORKSPACE_ROOT / "02-SCREEN-TO-TEXT"
touchpad_gestures = WORKSPACE_ROOT / "04-TOUCHPAD-GESTURES"
yesko_runtime = CORE_ROOT / "04-YESKO-RUNTIME"
calculator = WORKSPACE_ROOT / "08-CALCULATOR"
macro_recorder = WORKSPACE_ROOT / "09-MACRO-RECORDER"
terminal_launchers = WORKSPACE_ROOT / "13-TERMINA-HOTKEYS"
y_editor = WORKSPACE_ROOT / "14-Y-EDITOR"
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
    ROOT / "tests" / "test_caelestia_dashboard_route.py",
    ROOT / "assets" / "pet" / "source" / "sprite-sheet.png",
    ROOT / "assets" / "audio" / "session.m4a",
    ROOT / "config" / "runtime" / "other-checklist.json",
    ROOT / "lib" / "hyprland-session.sh",
    screen_to_text / "bin" / "screen-to-text",
    screen_to_text / "README.md",
    touchpad_gestures / "README.md",
    touchpad_gestures / "src" / "four_finger_ocr.c",
    touchpad_gestures / "bin" / "four-finger-tap-control",
    touchpad_gestures / "scripts" / "build-four-finger-ocr",
    touchpad_gestures / "systemd" / "yesko-four-finger-ocr.service",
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
    macro_recorder / "bin" / "yesko-macro",
    macro_recorder / "lib" / "yesko_macro.py",
    macro_recorder / "hypr" / "action-macros.lua",
    macro_recorder / "tests" / "test_macro.py",
    terminal_launchers / "README.md",
    terminal_launchers / "bin" / "on",
    terminal_launchers / "bin" / "off",
    terminal_launchers / "bin" / "phone1",
    terminal_launchers / "bin" / "phone2",
    terminal_launchers / "bin" / "phone3",
    terminal_launchers / "bin" / "phone4",
    terminal_launchers / "bin" / "phone-control",
    terminal_launchers / "libexec" / "sudo-password-mode",
    terminal_launchers / "tests" / "test_terminal_hotkeys.sh",
    terminal_launchers / "bin" / "yesko-auto-copy-shell",
    terminal_launchers / "lib" / "yesko-auto-copy-shell.py",
    y_editor / "README.md",
    y_editor / "bin" / "swappy",
    y_editor / "bin" / "y-editor-control",
    y_editor / "scripts" / "build-y-editor",
    y_editor / "tests" / "test_y_editor.sh",
    y_editor / "upstream" / "LICENSE",
    y_editor / "upstream" / "meson.build",
    y_editor / "upstream" / "src" / "application.c",
    WORKSPACE_ROOT / "06-BATTERY-CONTROL" / "bin" / "bat",
    CORE_ROOT / "05-SYSTEM-DOCTOR" / "bin" / "doc",
    CORE_ROOT / "05-SYSTEM-DOCTOR" / "06-DNS-NETWORK-CONTROL" / "bin" / "dnsctl",
    CORE_ROOT / "05-SYSTEM-DOCTOR" / "06-DNS-NETWORK-CONTROL" / "systemd" / "70-nextdns-primary.conf",
    WORKSPACE_ROOT / "07-WALLPAPER-CONTROL" / "bin" / "caelestia-reapply-wallpaper-loop",
    WORKSPACE_ROOT / "07-WALLPAPER-CONTROL" / "patches" / "caelestia-wallpaper-scroll-loop.patch",
    WORKSPACE_ROOT / "07-WALLPAPER-CONTROL" / "tests" / "test_wallpaper_control.sh",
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

if any(hotkey_snippets.glob("alt-[0-9].txt")):
    raise SystemExit("Numeric saved snippets must not replace clipboard history or macro slots")

for path in (
    ROOT / "src" / "yesko_dashboard" / "dashboard.py",
    ROOT / "src" / "yesko_dashboard" / "branding.py",
    ROOT / "src" / "yesko_dashboard" / "paths.py",
    ROOT / "src" / "yesko_dashboard" / "registry.py",
    ROOT / "src" / "yesko_dashboard" / "services" / "audio.py",
    ROOT / "src" / "yesko_dashboard" / "services" / "launcher.py",
    terminal_hotkeys / "lib" / "yesko" / "hotkey.py",
    CORE_ROOT / "05-SYSTEM-DOCTOR" / "bin" / "doc",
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
if "04-YESKO-RUNTIME/lib/hyprland-session.sh" not in dashboard_session_shim:
    raise SystemExit("Dashboard compatibility shim does not delegate to 04-YESKO-RUNTIME")
if "04-YESKO-RUNTIME/lib/hyprland-session.sh" not in hotkey_runner:
    raise SystemExit("HOTKEY-TO-TEXT does not use the shared session cache")

for token in (
    "04-YESKO-RUNTIME",
    "session-environment.lua",
    "capture-hyprland-session",
    "build-hyprland-ipc",
):
    if token not in installer:
        raise SystemExit(f"Installer lacks shared runtime integration: {token}")

if "touchpad-four-finger-tap.service" not in installer:
    raise SystemExit("Installer must clean the removed legacy touchpad service")
for token in (
    "build-four-finger-ocr",
    "yesko-four-finger-ocr.service",
    "yesko-four-finger-ocr",
):
    if token not in installer:
        raise SystemExit(f"Installer lacks configurable four-finger tap integration: {token}")

for token in ("09-MACRO-RECORDER", "yesko-macro", "action-macros.lua"):
    if token not in installer:
        raise SystemExit(f"Installer lacks action macro integration: {token}")

for token in ("13-TERMINA-HOTKEYS", "phone1", "phone4", "migrate_known_launcher"):
    if token not in installer:
        raise SystemExit(f"Installer lacks terminal launcher integration: {token}")

for token in ("14-Y-EDITOR", "build-y-editor", "y-editor-control"):
    if token not in installer:
        raise SystemExit(f"Installer lacks Y Editor integration: {token}")

if (terminal_hotkeys / "bin" / "yesko-auto-copy-shell").exists():
    raise SystemExit("HOTKEY-TO-TEXT must not own the auto-copy shell")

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

if path_config["projects"]["yesko_runtime"] != "01-YCC-CORE/04-YESKO-RUNTIME":
    raise SystemExit("YESKO-RUNTIME is missing from the central path config")
if path_config["projects"]["calculator"] != "08-CALCULATOR":
    raise SystemExit("CALCULATOR is missing from the central path config")
expected_routes = [
    "terminal_hotkeys",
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
    "BATTERY-CONTROL",
    "DNS-NETWORK-CONTROL",
    "DNS_TOOL",
    "WALLPAPER_CONTROL_PROJECT",
    "WALLPAPER_TOOL",
    "CAELESTIA",
    "wallpaper_control_menu",
    "run_wallpaper_action",
    "OTHER",
    "OTHER_CHECKLIST_PATH",
    "PORTAL",
    "SYNCTHING_WEB_GUI",
    "table_section",
):
    if token not in dashboard:
        raise SystemExit(f"Missing Dashboard route: {token}")

for token in (
    '"thk"',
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

for component_source in (terminal_hotkeys / "lib" / "yesko" / "hotkey.py",):
    if "yesko_dashboard.branding" not in component_source.read_text(encoding="utf-8"):
        raise SystemExit(f"Component does not reuse Dashboard branding: {component_source}")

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


# YCC cleanup regression guards — 2026-08-30

# Generated/runtime source must stay portable.
dns_service = (
    CORE_ROOT
    / "05-SYSTEM-DOCTOR"
    / "06-DNS-NETWORK-CONTROL"
    / "systemd"
    / "yesko-nextdns-failover.service"
)
dns_service_text = dns_service.read_text(encoding="utf-8")

if 'ExecStart="@DNSCTL_EXEC@" fallback-probe' not in dns_service_text:
    raise SystemExit(
        "DNS fallback service lost its portable dnsctl placeholder"
    )

if (
    "/mnt/work/PROJECTS/YESKO-CONTROL-CENTER"
    in dns_service_text
):
    raise SystemExit(
        "DNS fallback source unit contains a checkout-specific path"
    )


# The obsolete pre-canonical saved-snippet directory must not return.
legacy_snippet_dir = (
    WORKSPACE_ROOT
    / "03-HOTKEY-TO-TEXT"
    / "snippets"
)

if legacy_snippet_dir.exists():
    raise SystemExit(
        "legacy HOTKEY-TO-TEXT snippets directory returned"
    )


# Historical snapshots belong outside active source directories.
active_backup_roots = [
    CORE_ROOT
    / "02-GUI-DESIGN"
    / "qml"
    / "yesko",

    WORKSPACE_ROOT
    / "11-ANIME-ENGLISH"
    / "config",

    WORKSPACE_ROOT
    / "11-ANIME-ENGLISH"
    / "hypr",
]

for active_root in active_backup_roots:
    if not active_root.exists():
        continue

    for path in active_root.rglob("*"):
        if not path.is_file():
            continue

        if ".backup-" in path.name or ".bak-" in path.name:
            raise SystemExit(
                "ad-hoc backup returned to active source tree: "
                + str(path.relative_to(WORKSPACE_ROOT))
            )


print("PASS: YESKO Control Center core + independent feature structure")
print("PASS: legacy workspace folders absent")
print("PASS: native gestures plus isolated configurable four-finger tap")
print("PASS: canonical Dashboard names and CLI commands")
print("PASS: Syncthing is an external Web GUI portal")
print("PASS: event-driven Kitty PNG pet assets")
print("PASS: external Syncthing is the only Dashboard portal")
