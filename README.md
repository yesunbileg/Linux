# YESKO CONTROL CENTER

YESKO keeps its application shell in `01-YCC-CORE/` and each independent feature
in one numbered root folder. Core relocation never changes a feature's logic.

```text
YESKO-CONTROL-CENTER/
├── 01-YCC-CORE/
│   ├── 01-CLI-DESIGN/         terminal presentation and routing
│   ├── 02-GUI-DESIGN/         Quickshell/QML presentation
│   ├── 03-CONTROL-BACKEND/    Python adapter, manifest and updater
│   ├── 04-YESKO-RUNTIME/      shared on-demand Hyprland session/IPC
│   └── 05-SYSTEM-DOCTOR/      on-demand diagnostics
│       └── 06-DNS-NETWORK-CONTROL/
├── 02-SCREEN-TO-TEXT/         OCR capture backend
├── 03-HOTKEY-TO-TEXT/         text hotkey backend and generated bindings
├── 04-TOUCHPAD-GESTURES/      stationary four-finger OCR gesture
├── 05-SYNCTHING-MANAGER/      Syncthing terminal backend
├── 06-BATTERY-CONTROL/        battery limit and auto-switch backend
├── 07-WALLPAPER-CONTROL/      wallpaper patch and restore backend
├── 08-CALCULATOR/             native keyboard Calculator app and source
├── 09-MACRO-RECORDER/         timed keyboard, click, and touchpad-action macros
└── 10-YESKO-BROWSER-SCRIFTS/  browser userscripts for copy, download, and export
```

`01-YCC-CORE` contains only the shell shared by the whole application. A root
feature keeps its own backend, runtime, tests and documentation. Media and the
in-app Git/Commits feature are intentionally absent.

Install terminal/runtime links from `01-YCC-CORE/01-CLI-DESIGN/scripts/install.sh`;
reapply the GUI and Python adapter with
`01-YCC-CORE/03-CONTROL-BACKEND/bin/yesko-control`.

System Doctor is on-demand only:
`01-YCC-CORE/05-SYSTEM-DOCTOR/bin/doc --json` emits a
machine-readable health report, and `doc --ai [codex|gemini|hermes]` sends that
report to one read-only AI CLI for diagnosis. It creates no daemon, timer,
watcher, or idle AI process.
