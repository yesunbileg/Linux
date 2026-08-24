# YESKO CONTROL CENTER

YESKO is split by responsibility: `1-CLI-DESIGN/` and `2-GUI-DESIGN/` contain
presentation/design code, while every owned operational backend is a sibling
folder at this level.

```text
YESKO-CONTROL-CENTER/
├── 1-CLI-DESIGN/                    terminal menu, routing, and CLI presentation
├── 2-GUI-DESIGN/                    Quickshell/QML presentation (tracked in this repo)
├── 3-SCREEN-TO-TEXT/         OCR capture backend
├── 4-CONTROL-BACKEND/        Python actions, manifest, updater, native broker
├── 5-HOTKEY-TO-TEXT/         text hotkey backend and generated bindings
├── 6-TOUCHPAD-GESTURES/      gesture backend
├── 7-YESKO-RUNTIME/          shared Hyprland session/IPC runtime
├── 8-SYNCTHING-MANAGER/      Syncthing terminal backend
├── 9-YOUTUBE-DOWNLOADER/     video/audio download backend
├── 10-BATTERY-CONTROL/       battery limit and auto-switch backend
├── 11-SYSTEM-DOCTOR/         system diagnostics backend
├── 12-DNS-NETWORK-CONTROL/   DNS policy and failover backend
├── 13-CAELESTIA-CONTROL/     lyrics and Caelestia integration backend
├── 14-WALLPAPER-CONTROL/     wallpaper patch and restore backend
└── 15-CALCULATOR/            native keyboard Calculator app and source
```

The backend folders are intentionally siblings of the two presentation
folders. This keeps design code easy to find while preserving one checkout for
the tools that the Control Center launches. The only files outside this tree
are required host integrations such as `~/.local/bin` links, Quickshell's
installed overlay, Hyprland configuration, systemd units, and user state.

Install the terminal/runtime links from `1-CLI-DESIGN/scripts/install.sh`; install or
reapply the GUI and Python control backend with `4-CONTROL-BACKEND/bin/yesko-control`.
