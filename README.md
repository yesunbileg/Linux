# YESKO Control Center

YESKO Control Center is a seven-page visual control panel integrated into the existing Caelestia/Quickshell shell.

Pages:

1. Home
2. Input
3. Media
4. Power
5. Network & Security
6. Maintenance
7. Tools

The interface uses QML-driven live state, layered SVG shells, responsive layouts, keyboard navigation, reduced-motion support, contextual confirmation, and one persistent task system. It does not use a background YESKO daemon or fabricate progress percentages.

## Safety model

- Privileged commands pass through the compiled fixed-command allowlist in `libexec/yesko-auth-broker.c`.
- Password input is masked, sent only through stdin, cleared from the QML field, and not placed in argv or environment variables.
- DNS, sudo, update, rollback, battery-mode, and other dangerous changes use contextual confirmation.
- Update and rollback create safety snapshots before replacing managed state.
- Conflicting system-changing operations cannot run together.
- Closing while a task is active goes through one guarded close flow. Escape cancels the dialog, not the task.
- Numeric progress is shown only when the backend marks it reliable; otherwise the UI shows steps or indeterminate progress.

## Backend commands

```text
yesko-control snapshot --json
yesko-control status MODULE --json
yesko-control action MODULE ACTION --json
yesko-control task MODULE ACTION --json-lines
yesko-control update check|backup|run|reapply|rollback
```

Status is refreshed on open, manually, and after relevant actions. There is no continuous polling timer.

## Requirements

- Linux with the user's Caelestia/Quickshell setup
- Caelestia shell version compatible with `manifest.json` (`minimum_shell` currently `2.2.0`)
- Python 3
- A C compiler (`cc`, `gcc`, or `clang`) to build the authentication broker
- The optional YESKO tools listed in `manifest.json` for their corresponding pages/actions

Unavailable optional tools are shown as unavailable; the interface must not claim they are installed.

## Verify the source

```bash
python -m unittest discover -s tests -v
python tools/validate_qml_source.py
python tools/validate_qml_imports.py
python tools/validate_yesko_assets.py
python tools/validate_package.py
```

`qmllint` and live Quickshell rendering must additionally be checked on the real machine because they are unavailable in the build container used for this release.

## Install or reapply

Read [`docs/yesko-ui/INSTALL_AND_RUN.md`](docs/yesko-ui/INSTALL_AND_RUN.md) first.

The safe sequence is:

```bash
./bin/yesko-control update backup --json
./bin/yesko-control update check --json
./bin/yesko-control update reapply --json
```

`reapply` copies the QML overlay, patches the managed Caelestia/Hyprland integration markers, builds the authentication broker, creates `~/.local/bin/yesko-control` when safe, and verifies integration.

After installation, use `Super+Y` to toggle the window.

## Release verification status

The computer-independent suite passes. Exact Caelestia rendering, hardware behavior, command paths, compositor close behavior, and the installed overlay still require the real-machine checklist:

[`docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md`](docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md)
