# YESKO CLI

`CLI/` is the terminal presentation layer for the YESKO Control Center. It
owns the menu, routing, terminal UI, CLI tests, documentation, and installer.
Operational tools are sibling folders in the suite root and are resolved
through `config/paths.json`.

The suite root is `/mnt/work/PROJECTS/YESKO-CONTROL-CENTER`; see its README for
the complete ownership map. OCR is implemented by the sibling
`SCREEN-TO-TEXT/` backend and graphical design is in the sibling `GUI/`
repository. `CLI/` contains no backend source for those tools.

The historical product name `TERMINAL-DASHBOARD` remains in CLI labels and
environment variables for compatibility.

    TERMINAL-DASHBOARD/
    ├── CLI/
    ├── HOTKEY-TO-TEXT/
    ├── TOUCHPAD-GESTURES/
    ├── YOUTUBE-DOWNLOADER/
    ├── BATTERY-CONTROL/
    ├── ZUGEER-ALIGN/
    ├── DNS-NETWORK-CONTROL/
    ├── SUDO-SESSION-CONTROL/
    ├── CAELESTIA-CONTROL/
    ├── WALLPAPER-CONTROL/
    ├── SYSTEM-DOCTOR/
    └── YESKO-RUNTIME/

`CLI/` is the central terminal entrance and router. It owns only the
menu, routing, tests, documentation, and installer. It resolves every
tool through its sibling project folder and does not contain the other tools'
source code.

Dashboard paths and external endpoints are defined once in
`CLI/config/paths.json`; the visible root-menu metadata and stable route
IDs live in `CLI/config/tools.json`. The presentation layer reads those
files through `yesko_dashboard.paths` and `yesko_dashboard.registry`.

`HOTKEY-TO-TEXT/` owns `thk`, `hotkey.py`, and Alt text hotkeys.
`TOUCHPAD-GESTURES/` owns `tpg`, the native three-finger swipe templates, the
four-finger Enter reader source and binary, mutable runtime state, and the
one-shot action helper. `ZUGEER-ALIGN/` owns `zugeer-align`, which aligns transparent
PNG sprite frames without overwriting source files. `DNS-NETWORK-CONTROL/` owns `dnsctl`
and its project-local rollback snapshot; the managed `systemd-resolved` drop-in in
`/etc` is the required system integration. `CAELESTIA-CONTROL/` owns the
floating lyric tear-off, exact 1:1 drag behavior, and saved position state.
`WALLPAPER-CONTROL/` owns the Caelestia wallpaper scroll/loop patch, applies
both Caelestia patches, and owns compatibility checks, isolated tests,
archive/restore workflow, and its project-local command. `SYSTEM-DOCTOR/`
owns `doc` and the shared runtime checks. Syncthing remains an external Web GUI portal, not a Dashboard project
or direct terminal command. Hyprland only keeps the source line needed to load the project-local
touchpad state; the small user-service unit is the necessary system integration.

`SUDO-SESSION-CONTROL/` owns `sudo-session`. It manages the current user's
validated sudo authentication-cache timeout, can lock the current terminal
cache immediately, and can restore the existing system default. It never
stores a password.

`YESKO-RUNTIME/` owns the UI-independent Hyprland session cache and native IPC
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
`CLI/src/yesko_dashboard/branding.py` for the same YESKO logo and pet. The
Portal contains the external Syncthing Web GUI plus an `AI` item. AI
launches the existing `codex`, `codex1`, `gemini`, and `hermes` commands
directly; neither portal owns a workspace project folder or wrapper command.

`OTHER` is CLI-local mutable checklist state for small personal settings
and tools, stored at `CLI/config/runtime/other-checklist.json`. It is not
a standalone project or command.

`WEB AI TO TERMINAL` and `yesko-agent` remain separate projects.
