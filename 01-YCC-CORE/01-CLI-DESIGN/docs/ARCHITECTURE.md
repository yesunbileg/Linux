# CLI architecture

The terminal UI is a thin router:

```text
bin/yesko
  -> yesko_dashboard.dashboard
  -> config/tools.json + config/paths.json
  -> one focused feature command
```

`registry.py` validates navigation metadata. `services/` owns only generic
subprocess and session-audio support. `dashboard.py` owns interaction and view
composition; feature behavior stays in the owning numbered folder.

Core runtime helpers are under `01-YCC-CORE/04-YESKO-RUNTIME/`. They cache the
Hyprland session atomically and perform bounded one-shot IPC. They do not add a
daemon, watcher or polling loop. System diagnostics and DNS control live under
`01-YCC-CORE/05-SYSTEM-DOCTOR/`.

Independent root features own their own runtime and tests:

- `02-SCREEN-TO-TEXT`: OCR
- `03-HOTKEY-TO-TEXT`: Alt text hotkeys and clipboard history
- `04-TOUCHPAD-GESTURES`: isolated gesture additions
- `05-BATTERY-CONTROL`: charging modes and optional auto-switch timer
- `06-CALCULATOR`: native calculator
- `07-MACRO-RECORDER`: on-demand AI-authored code combos
- `08-ANIME-ENGLISH`: learning JSON/SRT timeline overlay backend, data, config and tests
- `09-TERMINAL-HOTKEYS`: terminal helpers and the custom Phone settings and backend
- `10-Y-EDITOR`: modified Swappy source, selector backend and build integration

No feature source is duplicated in the CLI design folder.
