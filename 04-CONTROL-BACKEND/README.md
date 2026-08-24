# CONTROL-BACKEND

This folder owns the non-visual YESKO Control Center backend: the Python
action/status contracts, manifest, updater, native authentication broker, and
regression tests. It is launched through `bin/yesko-control` and supplies the
stable launcher used by the GUI.

Presentation code stays in the sibling `01-CLI-DESIGN/` and `02-GUI-DESIGN/` folders. Operational
tool implementations stay in their focused sibling backends, including
`03-SCREEN-TO-TEXT/` and `05-HOTKEY-TO-TEXT/`.

```bash
make check
./bin/yesko-control update check --json
./bin/yesko-control update backup --json
./bin/yesko-control update reapply --json
```

The manifest deliberately uses suite-relative paths so the checkout can move
without embedding machine-specific source locations. Host integrations and
user state remain at their required XDG, Hyprland, systemd, and archive paths.
