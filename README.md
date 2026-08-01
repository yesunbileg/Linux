# YESKO Control Center

This repository is the canonical project reconstructed from the YESKO Control Center
overlay that was running successfully in Caelestia on 2026-08-01.

## Canonical paths

- Project: `/mnt/work/PROJECTS/YESKO-CONTROL-CENTER`
- Installed QML overlay: `~/.config/quickshell/caelestia/modules/yesko`
- Shell integration: `~/.config/quickshell/caelestia/shell.qml`
- Shortcut: `Super+Y` → `caelestia:yesko`
- Compatibility link: `~/YESKO-CONTROL-CENTER` → canonical project

The compatibility link is intentional. The already-running Quickshell instance loaded
the former absolute backend path before migration. Keeping the link allows that process
to finish normally without restarting Caelestia. New shell instances use the canonical
path stored in `qml/yesko/Backend.qml`.

## Project contents

- `qml/yesko/`: exact running UI overlay, with only the backend path migrated.
- `bin/yesko-control`: one-shot CLI entry point.
- `src/yesko_control/`: status, action, task, update, backup and rollback backend.
- `libexec/yesko-auth-broker.c`: fixed-command privileged authentication broker.
- `manifest.json`: host integration, external tool paths and snapshot coverage.
- `patches/`: managed Caelestia integration notes.
- `tests/`: backend, update and current-overlay integration checks.

YESKO does not run a separate polling daemon. The QML backend starts one-shot commands
for refreshes and actions, and transient processes only while a task is active.

## Verify

```bash
python -m unittest discover -s tests -v
python tools/validate_qml_source.py
python tools/validate_qml_imports.py
./bin/yesko-control snapshot --json
```

Run update/reapply only after creating a safety snapshot and validating in a disposable
Caelestia configuration. Do not overwrite stock Nexus components.
