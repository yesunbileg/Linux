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

The one-shot `bin/text-hotkey` runner saves the clipboard, offers the selected
text or image, checks its current MIME type and exact bytes, then sends the
application's paste shortcut and allows a grace period for readers. A Wayland
transfer does not identify the requesting application or prove text insertion.
It restores the clipboard only if the current MIME type and bytes still match
its temporary offer. It does not deliberately replace a newer selection or
guess when ownership cannot be checked. These checks are best effort:
`wl-clipboard` cannot compare and restore atomically or recreate distinct rich
formats. If the current clipboard contains formats that cannot be saved
together (for example, plain text plus HTML), the runner leaves it unchanged
and does not paste. It never evaluates snippet content as code. Overlapping
clipboard transactions are rejected with a non-blocking `flock` (util-linux).

Build with `make -C 03-HOTKEY-TO-TEXT`. Matching Hyprland headers are required;
rebuild after a Hyprland upgrade. Save/Rebuild builds automatically.
`thk --probe` reads mapping count, runner and session readiness without pasting.
Generated Lua loads from `~/.config/caelestia/hypr-user.lua`. Source and mutable
snippets are canonical in this feature. Failures use the existing hotkey log;
no new clipboard watcher is installed.

Clipboard-history images use Ctrl+V so image-aware terminal applications can
read the binary clipboard directly. Terminal text continues to use Ctrl+Shift+V.
A plain shell has no image-attachment handler.
