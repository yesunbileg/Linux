# YESKO CLI DESIGN

`01-CLI-DESIGN/` is the terminal presentation/design layer for the YESKO Control
Center. It
owns the menu, routing, terminal UI, CLI tests, documentation, and installer.
Operational tools are sibling folders in the suite root and are resolved
through `config/paths.json`.

The suite root is `/mnt/work/PROJECTS/YESKO-CONTROL-CENTER`; see its README for
the complete ownership map. OCR is implemented by the sibling
`03-SCREEN-TO-TEXT/` backend and graphical design is in the sibling `02-GUI-DESIGN/`
repository. `01-CLI-DESIGN/` contains no backend source for those tools.

The historical product name `TERMINAL-DASHBOARD` remains in CLI labels and
environment variables for compatibility.

    TERMINAL-DASHBOARD/
    ├── 01-CLI-DESIGN/
    ├── 02-GUI-DESIGN/
    ├── 03-SCREEN-TO-TEXT/
    ├── 04-CONTROL-BACKEND/
    ├── 05-HOTKEY-TO-TEXT/
    ├── 06-TOUCHPAD-GESTURES/
    ├── 07-YESKO-RUNTIME/
    ├── 08-SYNCTHING-MANAGER/
    ├── 09-YOUTUBE-DOWNLOADER/
    ├── 10-BATTERY-CONTROL/
    ├── 11-SYSTEM-DOCTOR/
    ├── 12-DNS-NETWORK-CONTROL/
    ├── 13-CAELESTIA-CONTROL/
    ├── 14-WALLPAPER-CONTROL/
    └── 15-CALCULATOR/

`01-CLI-DESIGN/` is the central terminal entrance and router. It owns only the
menu, routing, tests, documentation, and installer. It resolves every
tool through its sibling project folder and does not contain the other tools'
source code.

Dashboard paths and external endpoints are defined once in
`01-CLI-DESIGN/config/paths.json`; the visible root-menu metadata and stable route
IDs live in `01-CLI-DESIGN/config/tools.json`. The presentation layer reads those
files through `yesko_dashboard.paths` and `yesko_dashboard.registry`.

`05-HOTKEY-TO-TEXT/` owns `thk`, `hotkey.py`, and Alt text hotkeys.
`06-TOUCHPAD-GESTURES/` owns `tpg`, the native three-finger swipe templates, the
four-finger Enter reader source and binary, mutable runtime state, and the
one-shot action helper. `12-DNS-NETWORK-CONTROL/` owns `dnsctl`
and its project-local rollback snapshot; the managed `systemd-resolved` drop-in in
`/etc` is the required system integration. `13-CAELESTIA-CONTROL/` owns the
floating lyric tear-off, exact 1:1 drag behavior, and saved position state.
`14-WALLPAPER-CONTROL/` owns the Caelestia wallpaper scroll/loop patch, applies
both Caelestia patches, and owns compatibility checks, isolated tests,
archive/restore workflow, and its project-local command. `11-SYSTEM-DOCTOR/`
owns `doc` and the shared runtime checks. Syncthing remains an external Web GUI portal, not a Dashboard project
or direct terminal command. Hyprland only keeps the source line needed to load the project-local
touchpad state; the small user-service unit is the necessary system integration.

`15-CALCULATOR/` owns the complete native Qt/QML Standard Calculator app that
opens from the physical `KEY_CALC` / `XF86Calculator` key, including its
engine, UI, converter, tests, desktop entry, and Hyprland audit. The GUI
`Others` page only documents its presence and does not duplicate or launch it.

`07-YESKO-RUNTIME/` owns the UI-independent Hyprland session cache and native IPC
shared by hotkey and touchpad actions. Session variables are captured once at
Hyprland startup; stale state is refreshed on demand. It has no daemon, timer,
polling loop, or idle process.

The Dashboard renders its pet from project-local PNG poses through Kitty's
graphics protocol. A pose changes only when the selected menu item changes;
there is no timer, daemon, or idle animation process. The text-only dashboard
remains the automatic fallback in non-Kitty or narrow terminals. Set
`YESKO_PET_DISABLE=1` to force that fallback. Terminal resize events trigger an
immediate event-driven reflow, and ANSI-aware truncation keeps the selected row
cyan even when descriptions need an ellipsis.

The eight interactive owned component entry screens reuse
`01-CLI-DESIGN/src/yesko_dashboard/branding.py` for the same YESKO logo and pet. The
Portal contains the external Syncthing Web GUI plus an `AI` item. AI
launches the existing `codex`, `codex1`, `gemini`, and `hermes` commands
directly; neither portal owns a workspace project folder or wrapper command.

`OTHER` is CLI-local mutable checklist state for small personal settings
and tools, stored at `01-CLI-DESIGN/config/runtime/other-checklist.json`. It is not
a standalone project or command.

`WEB AI TO TERMINAL` and `yesko-agent` remain separate projects.
