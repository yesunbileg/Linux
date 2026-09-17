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
│   └── 05-SYSTEM-DOCTOR/      AI-only on-demand diagnostics and Codex skill
│       └── 06-DNS-NETWORK-CONTROL/
├── 02-SCREEN-TO-TEXT/         OCR capture backend
├── 03-HOTKEY-TO-TEXT/         text hotkey backend and generated bindings
├── 04-TOUCHPAD-GESTURES/      configurable stationary four-finger tap
├── 06-BATTERY-CONTROL/        battery limit and auto-switch backend
├── 07-WALLPAPER-CONTROL/      wallpaper patch and restore backend
├── 08-CALCULATOR/             native keyboard Calculator app and source
├── 09-MACRO-RECORDER/         timed keyboard, click, and touchpad-action macros
├── 10-YESKO-BROWSER/          browser userscripts for copy, download, and export
├── 11-ANIME-ENGLISH/          timeline-aware anime English learning overlay
├── 12-THUNAR/                 Thunar custom actions and file-manager enhancements
├── 13-TERMINA-HOTKEYS/        terminal helpers, phone launchers and sudo password mode
└── 14-Y-EDITOR/               YESKO Swappy-derived screenshot editor
```

`01-YCC-CORE` contains only the shell shared by the whole application. A root
feature keeps its own backend, runtime, tests and documentation. Media and the
in-app Git/Commits feature are intentionally absent.

Install terminal/runtime links from `01-YCC-CORE/01-CLI-DESIGN/scripts/install.sh`;
reapply the GUI and Python adapter with
`01-YCC-CORE/03-CONTROL-BACKEND/bin/yesko-control`.

System Doctor is AI-only and on-demand:
`01-YCC-CORE/05-SYSTEM-DOCTOR/bin/doc --agent-report` emits compact,
failure-first audit evidence for the System Doctor Codex skill. It creates no
daemon, timer, watcher, or idle AI process.

## Archive policy

Historical project backups and source history are stored outside the checkout
under `/mnt/work/ARCHIVE/PROJECTS/YESKO-CONTROL-CENTER/`, preserving their
repository-relative paths. Runtime recovery copies required by a feature's
atomic data contract remain with that feature.
