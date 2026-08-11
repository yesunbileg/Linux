# YESKO Control Center

YESKO is a desktop control-center extension for Caelestia Shell 2.2.0. It adds
media downloads and lyrics, text hotkeys, pointer/touchpad controls, battery
policy, managed DNS, Syncthing, project commits, and screen-to-text tools.

The application is intentionally a one-shot architecture: QML starts the
Python CLI for status or actions, and no separate YESKO polling daemon runs in
the background.

## Repository layout

| Path | Responsibility |
| --- | --- |
| `qml/yesko/` | Caelestia/Quickshell UI overlay |
| `src/yesko_control/` | CLI contracts, adapters, Git operations, update and rollback |
| `src/native/` | Fixed-route authentication broker source |
| `bin/yesko-control` | Source-checkout launcher |
| `manifest.json` | Host integration, external commands, state and snapshot policy |
| `data/` | Local user data; ignored by Git except its README |
| `patches/` | YESKO-owned integration configuration and marker documentation |
| `tests/` | Backend, security, update and runtime integration regressions |
| `tools/` | QML/source validation utilities |
| `docs/` | Architecture, development and historical audit documentation |

## Runtime requirements

- Caelestia Shell 2.2.0 or a compatible newer version
- Quickshell and Qt/QML tooling
- Python 3.11 or newer; the backend uses only the standard library
- a C11 compiler for the small authentication broker
- the external commands declared in `manifest.json`

The default command entries are relative to the sibling `TERMINAL-DASHBOARD`
project. They are separate tools with their own ownership and therefore remain
external. Every command can be overridden without editing source, for example:

```bash
YESKO_COMMAND_DOWNLOADER=/opt/yesko/bin/ytd \
  ./bin/yesko-control status downloads --json
```

The general override name is `YESKO_COMMAND_<MANIFEST_KEY>` in uppercase.

## Install or reapply

Create a safety snapshot first when applying to a live desktop:

```bash
./bin/yesko-control update backup --json
./bin/yesko-control update reapply --json
```

Reapply installs only runtime artifacts that must live outside the checkout:

- QML overlay: `~/.config/quickshell/caelestia/modules/yesko`
- launcher link: `~/.local/bin/yesko-control`
- broker: `~/.local/libexec/yesko-control/auth-broker`
- stable project link: `~/YESKO-CONTROL-CENTER`
- marked Caelestia/Hyprland integration blocks documented in `patches/README.md`

The stable project link lets installed QML reach project-local user data
without embedding a machine-specific `/mnt/...` path.

## Local and external state

- `data/hotkey-notes.json` stays inside this checkout and is never committed.
- download preferences and floating-lyrics geometry are desktop runtime state
  under `~/.local/state/quickshell/caelestia/`.
- generated Python bytecode follows XDG cache ownership under
  `${XDG_CACHE_HOME:-~/.cache}/yesko-control/` rather than polluting the checkout.
- update snapshots stay outside the repository at the manifest-configured
  archive root because they may be large and must survive checkout damage.
- system configuration and services remain at their required OS locations.

See [architecture](docs/architecture.md) for the full ownership boundary.

## Verify

```bash
make check
```

Equivalent commands:

```bash
python3 -m unittest discover -s tests -v
python3 tools/validate_qml_source.py
python3 tools/validate_qml_imports.py
```

Runtime validation requires a Caelestia installation and is covered by the
integration tests when the installed overlay is available.

## Safety

Privileged actions are fixed in the native broker; arbitrary commands are not
accepted. Password bytes travel only over stdin and are wiped before exit.
Review [SECURITY.md](SECURITY.md) before changing privileged routes, snapshot
coverage, or project-command paths.
