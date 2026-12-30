# HOTKEY-TO-TEXT

- Alt+A…Z inserts saved text.
- Alt+Caps+A…Z inserts the second saved text layer.
- Alt+1…9 pastes clipboard-history entries 1…9; Alt+0 pastes entry 10.
- Alt+Caps+0…9 runs AI-authored code combos.
- Top-row and keypad numbers are equivalent independently of Num Lock.
- Caps alone toggles Caps Lock on release. Alt+Caps chords leave it unchanged.

YCC selects Alt or Alt+Caps, then one letter. Existing text files are migrated
without changing their contents. Numeric shortcuts are reserved for history
and combos. Old Caps/Shift+Caps text shortcuts are retired.

The native `caps-text.so` plugin handles physical keys inside Hyprland and
keeps US/Mongolian shortcuts independent of layout or Caps state. Ctrl, Shift,
Super and session-lock input do not trigger these shortcuts. Assigned chords
consume the key and run once; unassigned keys pass normally. The plugin has
no extra daemon, polling, timer or input-device reader. It temporarily disables
XKB Caps locking and implements the lone-tap toggle; disabling text hotkeys
unloads it and restores native Caps handling.

The one-shot runner uses the native Wayland ext-data-control transaction
when available. It snapshots all distinct MIME representations from one
selection (maximum 64 types / 128 MiB total, bounded read time), offers the
selected text or image, sends the application's paste shortcut once, and
restores the saved data while its temporary source is still owned. If a new
copy cancels the temporary source, that newer selection is not deliberately
replaced. The clipboard protocol has no atomic compare-and-set; a narrow
race remains. A transfer event is not proof of application insertion.

The restored selection has an on-demand owner process, as with wl-copy;
it exits when replaced or disconnected. Private runtime recovery files are
removed on success and retained only when restoration fails after mutation.
Recovery can be explicitly restored with build/clipboard-transaction
--restore DIRECTORY. If ext-data-control is unavailable, the old safe
single-format wl-clipboard fallback still refuses lossy rich selections.
The runner waits at most four seconds for the clipboard lock (not strict
FIFO), validates the target window before dispatch, and logs failed exits.
History suppression compares transaction payload hashes rather than ignoring
every concurrent copy. Lua C/V dispatch uses XKB physical codes 54/55.

Build with `make -C 03-HOTKEY-TO-TEXT`. Matching Hyprland headers are required; the optional native clipboard build uses wayland-client, wayland-protocols and libcrypto;
rebuild after a Hyprland upgrade. Save/Rebuild builds automatically.
`thk --probe` reads mapping count, runner and session readiness without pasting.
Generated Lua loads from `~/.config/caelestia/hypr-user.lua`. Source and mutable
snippets are canonical in this feature. Failures use the existing hotkey log;
no new clipboard watcher is installed.

Clipboard-history images use Ctrl+V so image-aware terminal applications can
read the binary clipboard directly. Terminal text continues to use Ctrl+Shift+V.
A plain shell has no image-attachment handler.
