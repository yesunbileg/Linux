# Architecture

The workspace parent contains twelve physical project folders. `DASHBOARD/` is not a
container for the other tools: it is the `yesko` terminal entry point and routes
to its siblings through the validated central path configuration.

Dashboard's internal boundaries are:

- `config/paths.json`: project paths, executable paths, and external endpoints
- `config/tools.json`: root-menu metadata, order, shortcuts, and stable route IDs
- `yesko_dashboard/registry.py`: registry validation and loading
- `yesko_dashboard/services/`: subprocess and session-audio infrastructure
- `yesko_dashboard/dashboard.py`: terminal interaction and menu controllers

Project-owned commands:

- `DASHBOARD/bin/yesko`
- `05-HOTKEY-TO-TEXT/bin/thk`
- `06-TOUCHPAD-GESTURES/bin/tpg`
- `06-TOUCHPAD-GESTURES/bin/touchpad-action`
- `06-TOUCHPAD-GESTURES/src/four_finger_tap.c`
- `06-TOUCHPAD-GESTURES/bin/four-finger-tap`
- `09-YOUTUBE-DOWNLOADER/bin/ytd`
- `10-BATTERY-CONTROL/bin/bat`
- `10-BATTERY-CONTROL/systemd/yesko-battery-auto-switch*`
- `12-DNS-NETWORK-CONTROL/bin/dnsctl`
- `14-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop`
- `11-SYSTEM-DOCTOR/bin/doc`
- `15-CALCULATOR/src/CalculatorEngine.cpp`
- `15-CALCULATOR/qml/windows/CalculatorWindow.qml`
- `15-CALCULATOR/qml/views/StandardView.qml`
- `15-CALCULATOR/docs/hardware-key-audit.md`
- `07-YESKO-RUNTIME/bin/yesko-hypr-ipc`
- `07-YESKO-RUNTIME/lib/hyprland-session.sh`

`06-TOUCHPAD-GESTURES/` owns a compatibility action command and a small C reader
for the three-finger swipes plus stationary four-finger Enter tap. The reader uses
raw multi-touch events, blocks while idle, does no polling, and leaves the
four-finger horizontal workspace swipe unchanged. Its runtime marker remains
in the project; the external Hyprland integration is only a `dofile(...)` or
`source = ...` line that records the `tpg` state. The external systemd user
unit starts the project-local reader.

`07-YESKO-RUNTIME/` owns the shared on-demand Hyprland session resolver used by
the terminal hotkey and touchpad action helpers. The resolver supplies
`XDG_RUNTIME_DIR`, `HYPRLAND_INSTANCE_SIGNATURE`, and `WAYLAND_DISPLAY` to a
one-shot process when its inherited environment is incomplete. It exits with
that process and adds no daemon, timer, watcher, or polling loop.

Hyprland's session-start event writes those values plus the config-provider type
atomically beneath `$XDG_RUNTIME_DIR/yesko/`. Normal actions validate the cached
IPC socket without running discovery commands or the heavy `systeminfo` query.
The native IPC client uses 100 ms send/receive
timeouts; the touchpad reader links it directly, while the hotkey invokes the
small one-shot client. A stale socket can cause one safe refresh and retry only
before an action request is sent. Once the complete request is sent, it is never
retried and there is no second fallback dispatch, even if the acknowledgement
misses its deadline.

`10-BATTERY-CONTROL/` owns independent manual 95%/100% and safe 75%/80% limits.
Its separate `100% → 80% auto` mode is the only mode that arms the small
root-owned system timer. The timer wakes once per minute; at 100% it shows a
notification and returns the hardware threshold to 75%/80%.
`12-DNS-NETWORK-CONTROL/` owns `dnsctl`, the policy template, and rollback state. Its only
external surface is the deliberate `/etc/systemd/resolved.conf.d/70-nextdns-primary.conf`
drop-in managed by `dnsctl` with `sudo`. `13-CAELESTIA-CONTROL/` owns the Media
`Lyrics` tear-off, same-surface floating panel, exact 1:1 drag rules, and its
small JSON state. The panel reuses stock `LyricList.qml` and adds its exact input
region to the existing drawers surface instead of creating a top-layer window.
Pointer and panel movement stay 1:1. Release position and visibility are saved
atomically without a polling process.
`14-WALLPAPER-CONTROL/` rebuilds a user-local Caelestia tree from
the currently installed package source, applies the wallpaper and floating-
lyrics patches only after compatibility succeeds, and stores rollback
snapshots under `/mnt/work/ARCHIVE/projects/active/TERMINAL-DASHBOARD/14-WALLPAPER-CONTROL/rollback-snapshots/`.
`11-SYSTEM-DOCTOR/` owns the diagnostic
command.
`15-CALCULATOR/` owns the native calculator executable source and its
keyboard-key integration. The GUI `Others` page is an informational index
card only; it does not add a second calculator action route.
`DASHBOARD/` creates no background process. Hyprland recognizes left/right/up/down
swipes, and invokes the one-shot helper only after a completed gesture.
