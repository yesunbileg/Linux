# YESKO Insomnia

Linux adaptation of [Insomnia](https://github.com/krishhgg/Insomnia)'s timed
awake-session workflow, exposed as a YCC tab.

- `bin/insomniactl` starts and ends user `systemd-inhibit` sleep/idle and
  `handle-lid-switch` blockers, so a timed session can stay awake with the lid
  closed. The low-level lid-switch lock is honored even when logind is set to
  ignore high-level sleep blockers on lid close.
- A transient user systemd calendar timer ends each session automatically.
- Expiry callbacks verify the timer generation, so an old timer cannot end an
  extended session. Expiry service attempts are capped at three. The existing
  lid monitor checks the current deadline every 15 seconds and releases the
  inhibitor after a 60-second grace period if the timer fails. The service also
  has a fixed seven-day ceiling plus that grace period; extensions cannot exceed
  seven days from session start.
- Session state is atomically kept under `$XDG_RUNTIME_DIR/yesko/insomnia/`.
- `status` only reads state. Pending display/audio restoration is reported;
  `recover` explicitly retries it after an inactive session.
- While a session runs, UPower lid events turn the laptop's internal display off
  through Hyprland and mute the current audio outputs through WirePlumber.
- Opening the lid restores the display and each output's previous mute state.
  Ending the session also attempts restoration before releasing the inhibitor.
- Apps are left running. There is no application freezer, keyboard-backlight
  change, battery/temperature rule, privileged command, or permanent daemon.
- It does not modify the machine's global logind power policy.

The blockers last only while the user's systemd manager is running. The timed
calendar timer releases them at the selected end time. Keep the laptop on a hard,
ventilated surface, not in a closed bag. Lid actions require UPower, `gdbus`,
Hyprland, `wpctl`, and a WirePlumber audio session.
