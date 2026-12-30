# Terminal hotkeys and Phone

This folder owns the `phone` command and provides compatibility links for `yesko-auto-copy-shell`, whose canonical Linux source is now `../../Terminal/yesko-auto-copy-shell` (relative to the YCC repository root).
YCC installs their symlinks under `~/.local/bin`.

## Phone

Run `phone` in an interactive terminal or open Phone in YCC to show the same
Custom options. Choose USB or Wi-Fi, a device, whether to mirror the screen,
view-only or remote control, where audio plays, and streaming quality. Choose
connect-only to establish ADB without opening scrcpy.

Verified Wi-Fi devices are saved with their address and port. In YCC, click a
row under Saved devices to reconnect using the current screen and audio
settings. The terminal preselects the most recently used Wi-Fi address.
Use the connection form to enter a different IP and port. A bare IP uses
port 5555.

- **Set up Wi-Fi from USB.** Select an authorized USB phone while the phone and
  computer can reach each other on the same network. Keep the USB cable
  connected until the Wi-Fi identity check succeeds.
- **Pair with Wireless debugging.** On Android 11 or later, open Developer
  options → Wireless debugging → Pair device with pairing code. Enter the
  six-digit code, the address and port shown with that code, and the connection
  address and port on the main Wireless debugging screen. ADB handles
  authentication. The code is passed privately and never stored.
- **Terminal keys.** Use ↑/↓ or Tab/Shift+Tab to move, ←/→ to change values,
  Enter to select or run, and `r` to refresh devices. Home/End jump to the
  first row or Run. Esc closes the terminal form. The mirror runs separately
  and stays open.

For Phone-only installer updates, run
`01-YESKO-CORE/01-CLI-DESIGN/scripts/install.sh --phone-only` from the project
root.

## Shell helpers

- `yesko-auto-copy-shell` opens an interactive Bash and copies each completed
  command's plain-text output to the clipboard while preserving a real PTY.
- `ycopy` (Windows) opens an interactive PowerShell session and copies each
  completed command's text output to the clipboard. Run `ycopy-off` for
  interactive/full-screen programs, or `exit` to return to the caller.
- The former `on` and `off` sudoers controls are retired and removed by the
  installer. Privileged YCC actions use graphical authentication.
