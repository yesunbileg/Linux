# TOUCHPAD-GESTURES

A small C reader for three-finger swipes and the four-finger Enter tap. It
reads raw touchpad events directly, blocks while idle, performs no polling,
and uses no GPU. This keeps the gestures independent from Hyprland's changing
gesture API.

## Mappings

- 3-finger left: Forward
- 3-finger right: Back
- 3-finger up: Copy
- 3-finger down: Paste
- 4-finger stationary short tap: Enter

The existing four-finger horizontal workspace gesture remains owned by the
main Hyprland configuration and is not changed by this component.

`tpg` opens the master On/Off control for the raw swipe and tap reader.
`tpg --list` prints the current state. Terminal copy
and paste use Ctrl+Shift+C/V; other applications use Ctrl+C/V. The one-shot
compatibility action command remains available for tests and manual calls.
The resident C reader dispatches completed gestures directly over Hyprland's
Unix socket, without starting Bash, `hyprctl`, `jq`, or another child process.

Native actions get the live Hyprland connection from the `07-YESKO-RUNTIME`
session cache. This keeps compositor session discovery outside the Dashboard
UI and does not add a background process. After a Hyprland restart the reader
reloads that cache and retries once with a bounded timeout.

Run `tpg calibrate` when the four-finger Enter tap needs to match your hand.
It temporarily pauses only that tap service, measures five short stationary
four-finger taps, writes new duration and movement limits, then restores the
service. It never changes the workspace gesture, or
adds an idle process. Esc or Left before saving leaves the prior settings and
service state unchanged.

Swipes need three simultaneous touch contacts; the Enter tap needs four. This
touchpad exposes five kernel contact slots (`0-4`), so it meets both
requirements. Defaults are a 0.45 second tap and 2% movement per axis;
calibration stores the measured limits in `config/runtime/four-finger-tap.conf`.
The four-finger horizontal workspace swipe remains unchanged.

Mutable state is stored in `config/runtime/`. Hyprland's user configuration
only contains the source line that records the `tpg` state. The small systemd
user unit is the only required system integration; its source and runtime code
remain in this project.
