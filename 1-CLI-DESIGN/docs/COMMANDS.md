# Commands

## Hotkey diagnostics

Check the live hotkey configuration and its one-shot Hyprland session bridge
without pasting text:

    thk --probe

Only hotkey failures are written to `~/.local/state/yesko/hotkey.log`.
Normal hotkey use has no background process or logging overhead.

Probe the shared native IPC connection without sending a shortcut:

    yesko-hypr-ipc probe

Measure 50 read-only socket round trips without sending a shortcut:

    yesko-hypr-ipc latency-probe

The hotkey remains one-shot; the native IPC command exits after each action.

## Wallpaper control

Show the installed state without modifying files:

    caelestia-reapply-wallpaper-loop --status

Check whether both project patches apply to the installed Caelestia package:

    caelestia-reapply-wallpaper-loop --check

Rebuild and activate the user-local patched shell:

    caelestia-reapply-wallpaper-loop --apply

List and restore archived local shells:

    caelestia-reapply-wallpaper-loop --show-backups
    caelestia-reapply-wallpaper-loop --restore
    caelestia-reapply-wallpaper-loop --restore BACKUP_ID

The source command belongs to `14-WALLPAPER-CONTROL/`.
`~/.local/bin/caelestia-reapply-wallpaper-loop` must be a symlink to that
project-owned source.

Floating lyric position and visibility are stored in:

    13-CAELESTIA-CONTROL/config/floating-lyrics.json

They can be reset or hidden from
`yesko → OWN TOOLS → CAELESTIA → FLOATING-LYRICS`; drag movement is fixed 1:1.
