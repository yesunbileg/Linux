# TOUCHPAD-GESTURES

Hyprland-native three-finger swipes plus a small C four-finger tap reader. It
blocks on touchpad events, performs no polling, and uses no GPU.

## Mappings

- 3-finger left: Forward
- 3-finger right: Back
- 3-finger up: Copy
- 3-finger down: Paste
- 4-finger stationary short tap: Enter

The existing four-finger horizontal workspace gesture remains owned by the
main Hyprland configuration and is not changed by this component.

`tpg` opens the master On/Off control for both the native swipes and the
four-finger tap reader. `tpg --list` prints the current state. Terminal copy
and paste use Ctrl+Shift+C/V; other applications use Ctrl+C/V. The one-shot
action helper runs only after a completed gesture.

Run `tpg calibrate` when the four-finger Enter tap needs to match your hand.
It temporarily pauses only that tap service, measures five short stationary
four-finger taps, writes new duration and movement limits, then restores the
service. It never changes the three-finger mappings, workspace gesture, or
adds an idle process. Esc or Left before saving leaves the prior settings and
service state unchanged.

The tap needs four simultaneous touch contacts. This touchpad exposes five
kernel contact slots (`0-4`), so it meets that requirement. Defaults are a
0.45 second tap and 2% movement per axis; calibration stores the measured
limits in `config/runtime/four-finger-tap.conf`. The four-finger horizontal
workspace swipe remains unchanged.

Mutable state is stored in `config/runtime/`. Hyprland's user configuration
only contains the source line required to load the native swipe file. The small
systemd user unit is only the required system integration; its source and
runtime code remain in this project.
