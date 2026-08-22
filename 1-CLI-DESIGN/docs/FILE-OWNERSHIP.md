# File Ownership

| Project | Owns |
| --- | --- |
| `DASHBOARD/` | `yesko` terminal presentation, menu registry, path config, routing, tests, docs, installer, `OTHER` checklist state |
| `5-HOTKEY-TO-TEXT/` | `thk`, `hotkey.py`, Alt text hotkeys and snippets |
| `6-TOUCHPAD-GESTURES/` | `tpg`, native 3-finger/4-finger C reader, runtime state, compatibility action command, systemd unit template |
| `10-YOUTUBE-DOWNLOADER/` | `ytd` |
| `11-BATTERY-CONTROL/` | `bat`, 100%-to-80% timer templates and focused auto-switch test |
| `13-ZUGEER-ALIGN/` | `zugeer-align` PNG frame alignment |
| `14-DNS-NETWORK-CONTROL/` | `dnsctl`, NextDNS DoT + Quad9 policy template, project-local rollback snapshot |
| `17-SUDO-SESSION-CONTROL/` | `sudo-session`, user-scoped validated sudo cache-timeout policy |
| `15-CAELESTIA-CONTROL/` | Floating lyric tear-off patch plus mutable position and visibility state |
| `16-WALLPAPER-CONTROL/` | Caelestia wallpaper scroll/loop patch, reapply command, isolated tests and archive/restore workflow |
| `12-SYSTEM-DOCTOR/` | `doc` diagnostics |
| `7-YESKO-RUNTIME/` | Atomic Hyprland session cache, session-start hook, and bounded native Unix-socket IPC shared by hotkey and gesture actions |

Outside the workspace, only runtime symlinks, mutable user config, enabled
system/user-service units, Obsidian data, backups, and logs are expected.

`WEB AI TO TERMINAL` and `yesko-agent` are not owned by this workspace.
