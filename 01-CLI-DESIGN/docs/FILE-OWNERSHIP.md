# File Ownership

| Project | Owns |
| --- | --- |
| `DASHBOARD/` | `yesko` terminal presentation, menu registry, path config, routing, tests, docs, installer, `OTHER` checklist state |
| `05-HOTKEY-TO-TEXT/` | `thk`, `hotkey.py`, Alt text hotkeys and snippets |
| `06-TOUCHPAD-GESTURES/` | `tpg`, native 3-finger/4-finger C reader, runtime state, compatibility action command, systemd unit template |
| `09-YOUTUBE-DOWNLOADER/` | `ytd` |
| `10-BATTERY-CONTROL/` | `bat`, 100%-to-80% timer templates and focused auto-switch test |
| `12-DNS-NETWORK-CONTROL/` | `dnsctl`, NextDNS DoT + Quad9 policy template, project-local rollback snapshot |
| `13-CAELESTIA-CONTROL/` | Floating lyric tear-off patch plus mutable position and visibility state |
| `14-WALLPAPER-CONTROL/` | Caelestia wallpaper scroll/loop patch, reapply command, isolated tests and archive/restore workflow |
| `11-SYSTEM-DOCTOR/` | `doc` diagnostics |
| `15-CALCULATOR/` | Native Qt/QML Standard Calculator app, engine, converter, tests, desktop entry, and Calculator-key audit |
| `07-YESKO-RUNTIME/` | Atomic Hyprland session cache, session-start hook, and bounded native Unix-socket IPC shared by hotkey and gesture actions |

Outside the workspace, only runtime symlinks, mutable user config, enabled
system/user-service units, Obsidian data, backups, and logs are expected.

`WEB AI TO TERMINAL` and `yesko-agent` are not owned by this workspace.
