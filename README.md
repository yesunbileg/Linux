# YESKO CONTROL CENTER

YESKO is split by responsibility: `01-CLI-DESIGN/` and `02-GUI-DESIGN/` contain
presentation/design code, while every owned operational backend is a sibling
folder at this level.

```text
YESKO-CONTROL-CENTER/
├── 01-CLI-DESIGN/                    terminal menu, routing, and CLI presentation
├── 02-GUI-DESIGN/                    Quickshell/QML presentation (tracked in this repo)
├── 03-SCREEN-TO-TEXT/         OCR capture backend
├── 04-CONTROL-BACKEND/        Python actions, manifest, updater, native broker
├── 05-HOTKEY-TO-TEXT/         text hotkey backend and generated bindings
├── 07-YESKO-RUNTIME/          shared Hyprland session/IPC runtime
├── 08-SYNCTHING-MANAGER/      Syncthing terminal backend
├── 09-YOUTUBE-DOWNLOADER/     video/audio download backend
├── 10-BATTERY-CONTROL/       battery limit and auto-switch backend
├── 11-SYSTEM-DOCTOR/         system diagnostics backend
├── 12-DNS-NETWORK-CONTROL/   DNS policy and failover backend
├── 13-CAELESTIA-CONTROL/     lyrics and Caelestia integration backend
├── 14-WALLPAPER-CONTROL/     wallpaper patch and restore backend
├── 15-CALCULATOR/            native keyboard Calculator app and source
└── 16-MACRO-RECORDER/        timed keyboard, click, and touchpad-action macros
```

The backend folders are intentionally siblings of the two presentation
folders. This keeps design code easy to find while preserving one checkout for
the tools that the Control Center launches. The only files outside this tree
are required host integrations such as `~/.local/bin` links, Quickshell's
installed overlay, Hyprland configuration, systemd units, and user state.

Install the terminal/runtime links from `01-CLI-DESIGN/scripts/install.sh`; install or
reapply the GUI and Python control backend with `04-CONTROL-BACKEND/bin/yesko-control`.

System Doctor is on-demand only: `11-SYSTEM-DOCTOR/bin/doc --json` emits a
machine-readable health report, and `doc --ai [codex|gemini|hermes]` sends that
report to one read-only AI CLI for diagnosis. It creates no daemon, timer,
watcher, or idle AI process.
