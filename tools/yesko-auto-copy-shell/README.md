# YCOPY — yesko-auto-copy-shell

Canonical Linux source for YCOPY v4.11. Runs interactive Bash in a real PTY and copies completed command output and the returning prompt to the clipboard.

- `bin/yesko-auto-copy-shell`: launcher (requires a terminal).
- `lib/yesko-auto-copy-shell.py`: PTY relay and clipboard logic.
- `tests/test_auto_copy_shell.py`: isolated regression tests.

The installed command is `~/.local/bin/yesko-auto-copy-shell`, a direct symlink to `bin/yesko-auto-copy-shell`. The existing YCC Alt+C snippet uses that command unchanged. Legacy YCC source paths are compatibility symlinks, not source copies. The YCC installer resolves the launcher to its canonical path.

Run tests: `PYTHONDONTWRITEBYTECODE=1 python3 tests/test_auto_copy_shell.py`.

Requirements: Linux, Bash, Python 3; clipboard via wl-copy, xclip, xsel or supported OSC52. The runtime fallback remains `~/.local/state/yesko-last-output.txt` (not project source). Historical backups are outside the active project in `/mnt/work/ARCHIVE/Terminal/yesko-auto-copy-shell/legacy-20261210/`.

## v4.11

- Long bracketed pastes, chained commands, heredocs, stderr and large plain-text output are covered by PTY regression tests.
- Complete canonical input echo lines typed during a running command are removed from the clipboard only when the byte match is unique and non-overlapping. The live terminal remains unchanged. A shared PTY cannot identify every interleaved echo with certainty; ambiguous or edited input is retained.
- The existing 32 MiB capture limit and intentional skips for binary, alternate-screen and cancelled commands remain in effect.
