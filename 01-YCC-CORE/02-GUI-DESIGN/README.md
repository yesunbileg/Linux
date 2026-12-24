# YESKO GUI DESIGN

This folder owns only Quickshell/QML presentation, page composition, reusable
visual components and static QML validation. It calls the stable
`~/.local/bin/yesko-control` launcher and never duplicates backend logic.

Core backend code is in `../03-CONTROL-BACKEND/`. Independent feature code such
as OCR, Hotkeys, Battery and Macros is in the repository root (`../../`).

Top-level navigation is `Input`, `Macros`, `Phone`, `Anime English`, and `Others`.
`Others` contains editable feature information,
compact Power/NextDNS controls, and personal hotkey notes. Media and
in-app Git/Commits actions are not part of YCC.

Run validation from `01-YCC-CORE/03-CONTROL-BACKEND/`:

```bash
make check
```
