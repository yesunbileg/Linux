# YESKO GUI

This repository is the presentation layer for YESKO Control Center. It owns
the Quickshell/QML design, page composition, visual components, and QML source
validation only.

Operational code lives in sibling folders of the suite, especially
`../CONTROL-BACKEND/`, `../SCREEN-TO-TEXT/`, and `../HOTKEY-TO-TEXT/`. QML calls
the stable `~/.local/bin/yesko-control` launcher; it does not own or duplicate
those backends.

## Layout

- `qml/yesko/` — pages, components, navigation, and visual state
- `tools/` — QML/source validators
- `docs/ux-audit-2026-08.md` — design audit notes

Run the validators from the suite backend with
`make -C ../CONTROL-BACKEND validate`, or invoke the two scripts in `tools/`
directly. The GUI repository remains a nested Git repository so its design
history is independent from the suite backend history.
