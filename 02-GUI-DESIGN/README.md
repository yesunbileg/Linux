# YESKO GUI DESIGN

This repository is the presentation layer for YESKO Control Center. It owns
the Quickshell/QML design, page composition, visual components, and QML source
validation only.

Operational code lives in sibling folders of the suite, especially
`../04-CONTROL-BACKEND/`, `../03-SCREEN-TO-TEXT/`, and `../05-HOTKEY-TO-TEXT/`. QML calls
the stable `~/.local/bin/yesko-control` launcher; it does not own or duplicate
those backends.

## Layout

- `qml/yesko/` — pages, components, navigation, and visual state
- `tools/` — QML/source validators
- `docs/ux-audit-2026-08.md` — design audit notes

The `Others` page includes non-interactive Calculator and Screen to Text
information cards. The native keyboard Calculator app and all of its source
are owned by the suite root's `15-CALCULATOR/` folder, while OCR remains owned
by `03-SCREEN-TO-TEXT/`. These cards intentionally have no launch button or
execution control; OCR capture remains available from Input and the dedicated
keyboard shortcut.

Run the validators from the suite backend with
`make -C ../04-CONTROL-BACKEND validate`, or invoke the two scripts in `tools/`
directly. This folder is tracked as the numbered GUI-design sibling inside the
single YESKO-CONTROL-CENTER repository; its imported history remains available
through the parent repository's subtree history.
