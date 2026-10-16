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
- `06-BATTERY-CONTROL`: charging modes and optional auto-switch timer
- `08-CALCULATOR`: native calculator
- `09-MACRO-RECORDER`: on-demand AI-authored code combos
- `10-YESKO-BROWSER`: browser userscripts and their source
- `11-ANIME-ENGLISH`: learning JSON/SRT timeline overlay backend, data, config and tests
- `12-THUNAR`: Thunar custom actions and integration
- `13-TERMINA-HOTKEYS`: terminal helpers, phone launchers and explicit sudo password-mode helpers
- `14-Y-EDITOR`: modified Swappy source, selector backend and build integration
- `15-INSOMNIA`: timed awake sessions through transient user systemd units

No feature source is duplicated in the CLI design folder.
