# Terminal hotkeys and phone launchers

This feature owns the small `phone1` … `phone6` and `yesko-auto-copy-shell`
commands.
The files under `~/.local/bin` are generated symlinks installed by YCC; this
folder is the canonical source.

- `phone1` provides USB OTG keyboard/mouse control without ADB or mirroring.
- `phone2` prepares or connects Wi-Fi ADB without mirroring.
- `phone3` opens Wi-Fi scrcpy and reconnects only after a successful session.
- `phone4` uses its fixed Wi-Fi endpoint and mutes the duplicated laptop-side
  scrcpy audio stream.
- `phone5` pairs Android 11+ Wireless debugging from the six-digit pairing code,
  pairing endpoint, and connection endpoint shown by Android. The code is read
  from stdin and is never passed as a command-line argument or saved.
- `phone6` selects an authorized USB ADB phone and opens its screen in scrcpy
  for computer-side viewing and control. It targets serial `313ef5b9` by default
  to avoid opening a different attached phone; other devices require `--serial`.
- `yesko-auto-copy-shell` opens an interactive Bash and copies each completed
  command's plain-text output to the clipboard while preserving a real PTY.
- `ycopy` (Windows) opens an interactive PowerShell session and copies each
  completed command's text output to the clipboard. Run `ycopy-off` for
  interactive/full-screen programs, or `exit` to return to the caller.
- The former `on` and `off` sudoers controls are retired and removed by the
  installer. Privileged YCC actions use graphical authentication.

Phone authentication remains Android-owned. These launchers never bypass the
device RSA confirmation.
