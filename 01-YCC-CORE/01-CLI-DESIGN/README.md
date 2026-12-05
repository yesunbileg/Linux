# YESKO CLI DESIGN

`01-CLI-DESIGN/` is the terminal presentation layer for YESKO Control Center.
It owns the `yesko` menu, routing, shared terminal visuals, installer, tests and
CLI documentation. It does not own feature backend logic.

Core siblings live under `01-YCC-CORE/`; independent feature folders live at the
repository root. Paths are declared once in `config/paths.json`, while visible
menu order and stable route IDs live in `config/tools.json`.

```text
YESKO-CONTROL-CENTER/
├── 01-YCC-CORE/
│   ├── 01-CLI-DESIGN/
│   ├── 02-GUI-DESIGN/
│   ├── 03-CONTROL-BACKEND/
│   ├── 04-YESKO-RUNTIME/
│   └── 05-SYSTEM-DOCTOR/
├── 02-SCREEN-TO-TEXT/
├── 03-HOTKEY-TO-TEXT/
├── 04-TOUCHPAD-GESTURES/
├── 06-BATTERY-CONTROL/
├── 08-CALCULATOR/
├── 09-MACRO-RECORDER/
├── 10-YESKO-BROWSER/
├── 11-ANIME-ENGLISH/
├── 12-THUNAR/
├── 13-TERMINA-HOTKEYS/
├── 14-Y-EDITOR/
└── 15-INSOMNIA/
```

The CLI routes to Hotkeys, Battery, DNS, the Caelestia checklist and Syncthing. It creates no
idle process. Shared Hyprland session/IPC helpers are owned by
`../04-YESKO-RUNTIME/`; System Doctor and nested DNS control are owned by
`../05-SYSTEM-DOCTOR/`.

The historical `TERMINAL-DASHBOARD` label and environment names remain only for
runtime compatibility. The CLI-local `OTHER` checklist is stored atomically at
`config/runtime/other-checklist.json`.

Run all project-local CLI checks with:

```bash
./scripts/verify.sh
```


## Screenshot shortcut

`Super+Shift+S` captures each active monitor before any picker appears, displays
those snapshots on passive frozen backdrops, then opens Caelestia's native
freeze-and-clip picker. The native hover border, click-window selection, and
drag-region selection remain available; the selected region is copied by
Caelestia. Escape or an error closes the temporary backdrop and removes its
private snapshots. Invocations are serialized.

The screenshot helper requires `grim`, `hyprctl`, Caelestia's running Quickshell
instance, and Quickshell.
