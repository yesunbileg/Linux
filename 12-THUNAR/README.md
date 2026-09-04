# Thunar

Canonical YCC source for Thunar integrations and enhancements.

This feature may contain:

- custom actions
- hotkeys
- plugins and integration configuration
- thumbnail integration
- archive integration
- other Thunar-specific enhancements

## Current feature

### Copy Location

Hotkey: `Ctrl+Shift+C`

- No selected item: copy the current Thunar folder full path.
- One selected item: copy that item's full path.
- Multiple selected items: copy all full paths, one per line.

Runtime configuration is generated/reapplied from this feature source.

The YCC Others entry is informational only. It has no GUI button or toggle.

No daemon, polling loop, watcher, timer, or resident process is created.
