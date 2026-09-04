# YCC Core

This directory contains the shared YESKO Control Center shell:

- `01-CLI-DESIGN`: terminal presentation and installer
- `02-GUI-DESIGN`: Quickshell/QML presentation
- `03-CONTROL-BACKEND`: thin Python adapter, manifest and updater
- `04-YESKO-RUNTIME`: on-demand Hyprland session/IPC helpers
- `05-SYSTEM-DOCTOR`: AI-only on-demand diagnostics and canonical Codex skill,
  with `06-DNS-NETWORK-CONTROL` nested inside

Independent feature logic remains in its numbered repository-root folder.
Moving a feature integration path must not change that feature's behavior or
data format.
