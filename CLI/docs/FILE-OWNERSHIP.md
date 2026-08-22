# File Ownership

| Project | Owns |
| --- | --- |
| `DASHBOARD/` | `yesko` terminal presentation, menu registry, path config, routing, tests, docs, installer, `OTHER` checklist state |
| `HOTKEY-TO-TEXT/` | `thk`, `hotkey.py`, Alt text hotkeys and snippets |
| `TOUCHPAD-GESTURES/` | `tpg`, native 3-finger/4-finger C reader, runtime state, compatibility action command, systemd unit template |
| `YOUTUBE-DOWNLOADER/` | `ytd` |
| `BATTERY-CONTROL/` | `bat`, 100%-to-80% timer templates and focused auto-switch test |
| `ZUGEER-ALIGN/` | `zugeer-align` PNG frame alignment |
| `DNS-NETWORK-CONTROL/` | `dnsctl`, NextDNS DoT + Quad9 policy template, project-local rollback snapshot |
| `SUDO-SESSION-CONTROL/` | `sudo-session`, user-scoped validated sudo cache-timeout policy |
| `CAELESTIA-CONTROL/` | Floating lyric tear-off patch plus mutable position and visibility state |
| `WALLPAPER-CONTROL/` | Caelestia wallpaper scroll/loop patch, reapply command, isolated tests and archive/restore workflow |
| `SYSTEM-DOCTOR/` | `doc` diagnostics |
| `YESKO-RUNTIME/` | Atomic Hyprland session cache, session-start hook, and bounded native Unix-socket IPC shared by hotkey and gesture actions |

Outside the workspace, only runtime symlinks, mutable user config, enabled
system/user-service units, Obsidian data, backups, and logs are expected.

`WEB AI TO TERMINAL` and `yesko-agent` are not owned by this workspace.
