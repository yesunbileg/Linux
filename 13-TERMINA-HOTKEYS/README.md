# Terminal hotkeys and phone launchers

This feature owns the small `on`, `off`, `phone1` … `phone4`, and
`yesko-auto-copy-shell` commands.
The files under `~/.local/bin` are generated symlinks installed by YCC; this
folder is the canonical source.

- `on` enables normal password-protected sudo through a graphical PolicyKit
  prompt.
- `off` installs a validated per-user `NOPASSWD` sudoers rule through a
  graphical PolicyKit prompt.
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

Phone authentication remains Android-owned. These launchers never bypass the
device RSA confirmation.
