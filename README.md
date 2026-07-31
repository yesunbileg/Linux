# YESKO Control Center

`Super+Y` opens a singleton YESKO window inside the existing Caelestia shell. The UI reuses Nexus's window geometry, navigation, search, connected cards, typography, colours, rounding, switches, scrolling and page animations.

The backend is deliberately one-shot:

```text
yesko-control snapshot --json
yesko-control status MODULE --json
yesko-control action MODULE ACTION --json
yesko-control task MODULE ACTION --json-lines
yesko-control update check|run|reapply|rollback
```

Status is refreshed on open, manually, and after actions. There is no YESKO daemon or polling timer. Closing the window terminates any transient runner. The existing terminal `yesko` command is not modified.

Privileged actions use `libexec/yesko-auth-broker`, a compiled fixed-command allowlist. The password is masked in QML, cleared before the action begins, forwarded over stdin only, and wiped from the broker buffer after it is passed to `sudo`.

Run `yesko-control update reapply --json` after a Caelestia update to restore the project-owned overlay and bindings. A full update snapshots the managed custom layer under `/mnt/work/ARCHIVE/system/custom-layer/`, runs Caelestia's updater, reapplies the overlay, and exposes rollback when verification fails.

Tests use only Python's standard library:

```text
python -m unittest discover -s tests -v
```
