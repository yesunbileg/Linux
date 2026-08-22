# YESKO CONTROL CENTER

YESKO is split by responsibility: `CLI/` and `GUI/` contain presentation
code, while every owned operational backend is a sibling folder at this level.

```text
YESKO-CONTROL-CENTER/
├── CLI/                    terminal menu, routing, and CLI presentation
├── GUI/                    Quickshell/QML presentation (separate GUI repo)
├── CONTROL-BACKEND/        Python actions, manifest, updater, native broker
├── SCREEN-TO-TEXT/         OCR capture backend
├── HOTKEY-TO-TEXT/         text hotkey backend and generated bindings
├── SYNCTHING-MANAGER/      Syncthing terminal backend
├── CANVAS-TREE-UPDATER/    Obsidian canvas tree backend
├── TOUCHPAD-GESTURES/      gesture backend
├── YESKO-RUNTIME/           shared Hyprland session/IPC runtime
└── ...                     other focused operational backends
```

The backend folders are intentionally siblings of the two presentation
folders. This keeps design code easy to find while preserving one checkout for
the tools that the Control Center launches. The only files outside this tree
are required host integrations such as `~/.local/bin` links, Quickshell's
installed overlay, Hyprland configuration, systemd units, and user state.

Install the terminal/runtime links from `CLI/scripts/install.sh`; install or
reapply the GUI and Python control backend with `CONTROL-BACKEND/bin/yesko-control`.
