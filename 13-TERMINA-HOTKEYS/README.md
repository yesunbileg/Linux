# Terminal hotkeys and phone launchers

This feature owns the small `phone1` … `phone4` and `yesko-auto-copy-shell`
commands.
The files under `~/.local/bin` are generated symlinks installed by YCC; this
folder is the canonical source.

- `phone1` provides USB OTG keyboard/mouse control without ADB or mirroring.
- `phone2` prepares or connects Wi-Fi ADB without mirroring.
- `phone3` opens Wi-Fi scrcpy and reconnects only after a successful session.
- `phone4` uses its fixed Wi-Fi endpoint and mutes the duplicated laptop-side
  scrcpy audio stream.
- `yesko-auto-copy-shell` opens an interactive Bash and copies each completed
  command's plain-text output to the clipboard while preserving a real PTY.
- `ycopy` (Windows) opens an interactive PowerShell session and copies each
  completed command's text output to the clipboard. Run `ycopy-off` for
  interactive/full-screen programs, or `exit` to return to the caller.
- `on` enables normal sudo password prompting by removing this user's managed
  `/etc/sudoers.d/99-<user>-nopasswd` rule, then invalidates any cached sudo ticket.
- `off` explicitly disables sudo password prompting for this user by validating
  and atomically installing `NOPASSWD: ALL` through `pkexec`. These two commands
  are manual terminal controls; YCC GUI privileged actions still use their own
  graphical authentication flow.

Phone authentication remains Android-owned. These launchers never bypass the
device RSA confirmation.
