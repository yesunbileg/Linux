# Architecture and ownership

## Request flow

```text
Caelestia QML
  -> ~/.local/bin/yesko-control
  -> yesko_control.cli
  -> domain adapter / update / repository module
  -> allowlisted external command or atomic state write
  -> one JSON terminal response with the original requestId
```

`Backend.qml` owns the frontend request lifecycle. Python owns validation,
external command construction, structured results, update snapshots and Git
operations. UI controls display confirmed backend state rather than maintaining
an independent system-state copy.

## Python modules

- `config.py`: manifest validation and portable path/command resolution
- `process.py`: subprocess boundaries, redaction and atomic writes
- `repository.py`: constrained Git status, history, commit and push behavior
- `core.py`: domain adapters and the stable UI response envelope
- `update.py`: install, preflight, snapshots, update and rollback
- `cli.py`: argument parsing and exactly-one terminal error handling

## QML modules

- root files own window, navigation, page caching and backend lifecycle
- `pages/` contains only registered pages or intentional page wrappers
- `components/` contains reusable controls and active lyrics surfaces
- `PageRegistry.qml` is navigation metadata
- `PageCompRegistry.qml` is the matching runtime component order

Static validation fails when these registries diverge or a local QML file is
orphaned.

## Data ownership

| Data | Location | Why |
| --- | --- | --- |
| Hotkey notes | `data/` | User explicitly owns them with this project checkout |
| Download preferences | `~/.local/state/quickshell/caelestia/` | Installed desktop runtime state |
| Floating lyrics geometry | `~/.local/state/quickshell/caelestia/` | Installed desktop runtime state |
| Python bytecode | `${XDG_CACHE_HOME:-~/.cache}/yesko-control/` | Generated cache, not source or user data |
| Lyrics library | manifest-configured media directory | User media is large and shared with the lyrics helper |
| Update snapshots | manifest archive root | Large recovery data must survive checkout damage |
| QML overlay | Caelestia config | Quickshell import requirement |
| Broker/launcher | `~/.local/` | Installed runtime executable paths |
| Hyprland/systemd files | OS-required locations | External system integration |

The numbered feature folders remain separate ownership units inside the single
YESKO-CONTROL-CENTER repository. YESKO references them through relative
manifest entries and environment overrides instead of embedding host-absolute
paths in source.
