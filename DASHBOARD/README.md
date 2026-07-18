# TERMINAL-DASHBOARD

`TERMINAL-DASHBOARD` is a parent workspace containing independent physical
projects:

    TERMINAL-DASHBOARD/
    ├── DASHBOARD/
    ├── TERMINAL-HOTKEYS/
    ├── TOUCHPAD-GESTURES/
    ├── YOUTUBE-DOWNLOADER/
    ├── BATTERY-CONTROL/
    ├── CANVAS-TREE-UPDATER/
    ├── SYSTEM-DOCTOR/
    └── SYNCTHING-MANAGER/

`DASHBOARD/` is the central terminal entrance and router. It owns only the
menu, routing, tests, documentation, and installer. It resolves every
tool through its sibling project folder and does not contain the other tools'
source code.

`TERMINAL-HOTKEYS/` owns `thk`, `hotkey.py`, and Alt text hotkeys.
`TOUCHPAD-GESTURES/` owns `tpg`, the native three-finger swipe templates, the
four-finger Enter reader source and binary, mutable runtime state, and the
one-shot action helper. `SYSTEM-DOCTOR/` owns `doc` and the shared runtime
checks. `SYNCTHING-MANAGER/` owns `syn`, a keyboard-first manager for the local
Syncthing service. Hyprland only keeps the source line needed to load the project-local
touchpad state; the small user-service unit is the necessary system integration.

The Dashboard renders its pet from project-local PNG poses through Kitty's
graphics protocol. A pose changes only when the selected menu item changes;
there is no timer, daemon, or idle animation process. The text-only dashboard
remains the automatic fallback in non-Kitty or narrow terminals. Set
`YESKO_PET_DISABLE=1` to force that fallback. Terminal resize events trigger an
immediate event-driven reflow, and ANSI-aware truncation keeps the selected row
cyan even when descriptions need an ellipsis.

The seven component entry screens reuse
`DASHBOARD/src/yesko_dashboard/branding.py` for the same YESKO logo and pet. The
eighth `AI` item is intentionally a plain portal without that branding. It
launches the existing `codex`, `codex1`, `gemini`, and `hermes` commands
directly; it does not own an AI project folder or create wrapper commands.

`WEB AI TO TERMINAL` and `yesko-agent` remain separate projects.
