# Architecture

The workspace parent contains seven sibling projects. `DASHBOARD/` is not a
container for the other tools: it is the `yesko` terminal entry point and routes
to its siblings by resolving the parent of its own project directory.

Project-owned commands:

- `DASHBOARD/bin/yesko`
- `TERMINAL-HOTKEYS/bin/thk`
- `TOUCHPAD-GESTURES/bin/tpg`
- `TOUCHPAD-GESTURES/bin/touchpad-action`
- `TOUCHPAD-GESTURES/src/four_finger_tap.c`
- `TOUCHPAD-GESTURES/bin/four-finger-tap`
- `YOUTUBE-DOWNLOADER/bin/ytd`
- `BATTERY-CONTROL/bin/bat`
- `CANVAS-TREE-UPDATER/ctu`
- `SYSTEM-DOCTOR/bin/doc`

`TOUCHPAD-GESTURES/` owns the fixed native three-finger swipe templates, the
one-shot action helper, and a small C reader for the stationary four-finger
Enter tap. Its `config/runtime/touchpad-gestures.conf` is the mutable runtime
gesture config and only stores whether the master Touchpad switch is on or off.
The reader blocks on touchpad events, performs no polling, and leaves the
four-finger horizontal workspace swipe unchanged. Hyprland's user config only
sources that project file; the external systemd user unit starts the
project-local reader.

`SYSTEM-DOCTOR/` owns the diagnostic command. `DASHBOARD/` creates no background process. Hyprland recognizes left/right/up/down
swipes, and invokes the one-shot helper only after a completed gesture.
