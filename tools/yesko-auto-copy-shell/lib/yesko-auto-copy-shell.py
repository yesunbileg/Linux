#!/usr/bin/env python3
"""Run an interactive Bash whose command output is copied automatically.

The child shell always keeps a real pseudo-terminal.  This is important:
redirecting a command through tee(1) makes stdout cease to be a TTY and breaks
or changes interactive programs.  Private prompt markers let this relay tell
command output apart from the command line and the next prompt.
"""

from __future__ import annotations

import base64
import ctypes
import errno
import fcntl
import json
import os
import re
import secrets
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import termios
import time
import tty
from collections import deque
from pathlib import Path
from typing import Callable


VERSION = "4.11"
MAX_CAPTURE_BYTES = 32 * 1024 * 1024
READ_SIZE = 64 * 1024
MAX_IO_QUEUE_BYTES = 4 * 1024 * 1024


def write_all(fd: int, data: bytes) -> None:
    view = memoryview(data)
    while view:
        try:
            written = os.write(fd, view)
        except InterruptedError:
            continue
        if written <= 0:
            raise OSError(errno.EIO, "short terminal write")
        view = view[written:]


ALT_SCREEN_MODES = {b"47", b"1047", b"1049"}


def contains_alt_screen_enable(data: bytes) -> bool:
    """Detect DEC private-mode CSI that enables an alternate screen."""
    for match in re.finditer(rb"\x1b\[\?([0-9:;]*)h", data):
        params = match.group(1).replace(b":", b";").split(b";")
        if any(param in ALT_SCREEN_MODES for param in params):
            return True
    return False
GRAPHICS_SEQUENCES = (
    b"\x1b_G",       # kitty graphics protocol
    b"\x1bPq",       # sixel
    b"\x1b]1337;File=",  # iTerm-style inline image
)


class ByteQueue:
    """A bounded-loop-friendly byte queue without repeated large memmoves."""

    def __init__(self) -> None:
        self._chunks: deque[bytes] = deque()
        self._offset = 0
        self.size = 0

    def __bool__(self) -> bool:
        return self.size > 0

    def append(self, data: bytes) -> None:
        if data:
            self._chunks.append(data)
            self.size += len(data)

    def first(self) -> memoryview:
        return memoryview(self._chunks[0])[self._offset :]

    def consume(self, count: int) -> None:
        self.size -= count
        while count:
            available = len(self._chunks[0]) - self._offset
            if count < available:
                self._offset += count
                return
            count -= available
            self._chunks.popleft()
            self._offset = 0


def set_parent_death_signal() -> None:
    """Ask Linux to HUP the child shell if this relay disappears."""
    try:
        libc = ctypes.CDLL(None, use_errno=True)
        pr_set_pdeathsig = 1
        libc.prctl(pr_set_pdeathsig, signal.SIGHUP, 0, 0, 0)
    except Exception:
        # Closing the PTY still supplies the normal terminal hangup path.
        pass


def session_pids(session_id: int) -> list[int]:
    """Return live, non-zombie processes that still belong to a PTY session."""
    result: list[int] = []
    try:
        entries = os.scandir("/proc")
    except OSError:
        return result

    with entries:
        for entry in entries:
            if not entry.name.isdigit():
                continue
            pid = int(entry.name)
            try:
                if os.getsid(pid) != session_id:
                    continue
                stat = Path(f"/proc/{pid}/stat").read_text(
                    encoding="utf-8", errors="replace"
                )
                end = stat.rfind(")")
                if end >= 0 and stat[end + 2 : end + 3] == "Z":
                    continue
                result.append(pid)
            except (OSError, ProcessLookupError, PermissionError):
                continue
    return result


def signal_session(session_id: int, sig: int) -> None:
    for pid in session_pids(session_id):
        try:
            os.kill(pid, sig)
        except (OSError, ProcessLookupError, PermissionError):
            pass


def terminate_session(session_id: int) -> bool:
    """HUP -> TERM -> KILL every remaining process in the child PTY session."""
    for sig, grace in (
        (signal.SIGHUP, 0.15),
        (signal.SIGTERM, 0.35),
        (signal.SIGKILL, 0.50),
    ):
        if not session_pids(session_id):
            return True
        signal_session(session_id, sig)
        deadline = time.monotonic() + grace
        while time.monotonic() < deadline:
            if not session_pids(session_id):
                return True
            time.sleep(0.02)
    return not session_pids(session_id)


def copy_window_size(source_fd: int, target_fd: int) -> None:
    try:
        size = fcntl.ioctl(source_fd, termios.TIOCGWINSZ, b"\0" * 8)
        fcntl.ioctl(target_fd, termios.TIOCSWINSZ, size)
    except OSError:
        pass


def shell_rc(token: str) -> str:
    """Return the Bash rc file used by the child shell."""
    return f"""# Generated for one YCOPY shell.  Removed when that shell exits.
[[ -r ~/.bashrc ]] && source ~/.bashrc

# Mark the exact interval after Bash has read a command and before it prints
# the following prompt.  OSC 133 keeps Kitty's own prompt navigation working;
# OSC 777 is private and is removed by the parent relay.
PS0="${{PS0-}}"$'\\e]133;C\\a\\e]777;YCOPY;BEGIN;{token}\\a'
PS1='\\[\\e]133;A\\a\\]'"${{PS1-}}"'\\[\\e]777;YCOPY;PROMPT-END;{token}\\a\\]'

__yesko_prompt_end() {{
    local command_status=$?

    builtin printf '\\033]133;D;%u\\007' "$command_status"
    builtin printf '\\033]777;YCOPY;END;{token};%u\\007' "$command_status"
    # Returning 130 from PROMPT_COMMAND makes Bash treat the prompt hook itself
    # as interrupted and can suppress the next prompt.  Bash preserves the
    # user's original status independently for every array element and PS1.
    return 0
}}

# Keep existing prompt hooks and, crucially, keep array-valued
# PROMPT_COMMAND as an array.  Bash gives every element the user's original
# command status, so an existing scalar hook is safe as one array element too.
if [[ "$(builtin declare -p PROMPT_COMMAND 2>/dev/null)" == "declare -a"* ]]; then
    __YESKO_OLD_PROMPT_COMMAND=("${{PROMPT_COMMAND[@]}}")
    PROMPT_COMMAND=(__yesko_prompt_end "${{__YESKO_OLD_PROMPT_COMMAND[@]}}")
else
    __YESKO_OLD_PROMPT_COMMAND="${{PROMPT_COMMAND-}}"
    if [[ -n "$__YESKO_OLD_PROMPT_COMMAND" ]]; then
        PROMPT_COMMAND=(__yesko_prompt_end "$__YESKO_OLD_PROMPT_COMMAND")
    else
        PROMPT_COMMAND=(__yesko_prompt_end)
    fi
fi

printf '\\n'
printf '\\033[38;5;75m     ╭──────────────────────────────────────────────╮\\033[0m\\n'
printf '\\033[38;5;75m     │\\033[0m  \\033[1;38;5;255m󰆏  YCOPY\\033[0m \\033[38;5;111mv{VERSION}\\033[0m                   \\033[1;38;5;42m● ACTIVE\\033[0m \\033[38;5;75m│\\033[0m\\n'
printf '\\033[38;5;75m     ├──────────────────────────────────────────────┤\\033[0m\\n'
printf '\\033[38;5;75m     │\\033[0m  \\033[38;5;245mCAPTURE\\033[0m  output + prompt → clipboard       \\033[38;5;75m│\\033[0m\\n'
printf '\\033[38;5;75m     │\\033[0m  \\033[38;5;245mSHELL\\033[0m    real TTY  ·  type \\033[38;5;255mexit\\033[0m to leave   \\033[38;5;75m│\\033[0m\\n'
printf '\\033[38;5;75m     ╰──────────────────────────────────────────────╯\\033[0m\\n'
printf '\\n'
"""


def strip_escape_sequences(data: bytes) -> bytes:
    """Remove ANSI/terminal controls while leaving ordinary bytes unchanged."""
    # Plain text is the common case for large logs; avoid a Python loop.
    if b"\x1b" not in data:
        return data.translate(None, bytes(i for i in range(32)
                                          if i not in (8, 9, 10, 13)))
    output = bytearray()
    index = 0
    length = len(data)

    while index < length:
        byte = data[index]

        # Seven-bit escape sequences.
        if byte == 0x1B:
            index += 1
            if index >= length:
                break
            introducer = data[index]

            # CSI: ESC [ ... final-byte
            if introducer == 0x5B:
                index += 1
                while index < length:
                    final = data[index]
                    index += 1
                    if 0x40 <= final <= 0x7E:
                        break
                continue

            # OSC: ESC ] ... BEL or ST
            if introducer == 0x5D:
                index += 1
                while index < length:
                    current = data[index]
                    index += 1
                    if current == 0x07:
                        break
                    if current == 0x1B and index < length and data[index] == 0x5C:
                        index += 1
                        break
                continue

            # DCS, SOS, PM and APC strings: ESC P/X/^/_ ... ST
            if introducer in (0x50, 0x58, 0x5E, 0x5F):
                index += 1
                while index < length:
                    current = data[index]
                    index += 1
                    if current == 0x1B and index < length and data[index] == 0x5C:
                        index += 1
                        break
                continue

            # Other ESC sequences contain zero or more intermediate bytes
            # followed by one final byte.  index already points at the first
            # byte after ESC, so do not skip that byte.
            while index < length and 0x20 <= data[index] <= 0x2F:
                index += 1
            if index < length and 0x30 <= data[index] <= 0x7E:
                index += 1
            continue

        # Keep text layout controls; discard the remaining C0 controls.
        # Do not interpret bytes 0x80..0x9f as eight-bit controls: they are
        # valid continuation bytes in UTF-8 text (including Mongolian).
        if byte in (0x08, 0x09, 0x0A, 0x0D) or byte >= 0x20:
            output.append(byte)
        index += 1

    return bytes(output)


def apply_line_overwrites(data: bytes) -> bytes:
    """Normalize PTY CRLF and common progress-line/backspace overwrites."""
    data = data.replace(b"\r\n", b"\n")
    if b"\r" not in data and b"\b" not in data:
        return data

    rendered: list[str] = []
    line: list[str] = []
    cursor = 0
    text = data.decode("utf-8", "strict")

    def put(character: str) -> None:
        nonlocal cursor
        if cursor < len(line):
            line[cursor] = character
        else:
            if cursor > len(line):
                line.extend(" " for _ in range(cursor - len(line)))
            line.append(character)
        cursor += 1

    for character in text:
        if character == "\n":
            rendered.append("".join(line))
            line = []
            cursor = 0
        elif character == "\r":
            cursor = 0
        elif character == "\b":
            cursor = max(0, cursor - 1)
        elif character == "\t":
            put(character)
        else:
            put(character)

    if line or not text.endswith("\n"):
        rendered.append("".join(line))

    result = "\n".join(rendered)
    if text.endswith("\n"):
        result += "\n"
    return result.encode("utf-8")


def clipboard_text(raw: bytes) -> bytes | None:
    """Convert terminal output to safe plain UTF-8 clipboard text."""
    if not raw or b"\0" in raw:
        return None
    stripped = strip_escape_sequences(raw)
    if not stripped:
        return None
    try:
        stripped.decode("utf-8", "strict")
        return apply_line_overwrites(stripped)
    except UnicodeDecodeError:
        # Binary output should never replace a text clipboard.
        return None


def copied_notice(text: bytes, cursor_at_line_start: bool | None = None) -> bytes:
    """Return a compact status line placed between command output and PS1."""
    line_count = text.count(b"\n")
    if text and not text.endswith(b"\n"):
        line_count += 1
    line_label = "line" if line_count == 1 else "lines"
    byte_count = len(text)
    if byte_count < 1024:
        size = f"{byte_count} B"
    elif byte_count < 1024 * 1024:
        size = f"{byte_count / 1024:.1f} KB"
    else:
        size = f"{byte_count / (1024 * 1024):.1f} MB"

    # Output ending in a newline already leaves the cursor at the next line.
    if cursor_at_line_start is None:
        cursor_at_line_start = text.endswith(b"\n")
    prefix = b"" if cursor_at_line_start else b"\r\n"
    return prefix + (
        "\x1b[38;5;42m     ╭─ 󰆏  COPIED ─────────────────────────╮\x1b[0m\r\n"
        f"\x1b[38;5;245m     ╰─ {line_count} {line_label} · {size} · prompt included\x1b[0m\r\n"
    ).encode("utf-8")


def no_output_notice() -> bytes:
    """Return neutral feedback for a command whose output was empty."""
    return (
        "\x1b[38;5;111m     ╭─ 󰅖  NO OUTPUT ───────────────────────╮\x1b[0m\r\n"
        "\x1b[38;5;245m     ╰─ fallback text · prompt included\x1b[0m\r\n"
    ).encode("utf-8")


class Clipboard:
    def __init__(self, terminal_fd: int) -> None:
        self.terminal_fd = terminal_fd
        requested = os.environ.get("YESKO_COPY_BACKEND", "auto")
        is_kitty = os.environ.get("TERM") == "xterm-kitty" and bool(
            os.environ.get("KITTY_WINDOW_ID")
        )
        # wl-copy reports whether it could claim the Wayland clipboard.  OSC52
        # has no acknowledgement, so use it only when explicitly requested or
        # as a Kitty fallback after every native provider has failed.
        self.use_osc52 = requested == "osc52"
        self.allow_osc52_fallback = requested == "auto" and is_kitty
        self.state_path = Path.home() / ".local/state/yesko-last-output.txt"

    def _copy_osc52(self, data: bytes) -> bool:
        try:
            encoded = base64.b64encode(data)
            write_all(self.terminal_fd, b"\x1b]52;c;" + encoded + b"\x07")
        except OSError:
            return False
        return True

    def copy(self, data: bytes) -> bool:
        if self.use_osc52:
            return self._copy_osc52(data)

        commands: list[list[str]] = []
        if shutil.which("wl-copy"):
            commands.append(["wl-copy", "--type", "text/plain;charset=utf-8"])
        if shutil.which("xclip"):
            commands.append(["xclip", "-selection", "clipboard"])
        if shutil.which("xsel"):
            commands.append(["xsel", "-ib"])

        for command in commands:
            try:
                result = subprocess.run(
                    command,
                    input=data,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                    timeout=1.0,
                    check=False,
                )
                if result.returncode == 0:
                    return True
            except (OSError, subprocess.TimeoutExpired):
                continue

        if self.allow_osc52_fallback and self._copy_osc52(data):
            return True

        # Last-resort recoverable copy when no clipboard provider is available.
        try:
            self.state_path.parent.mkdir(parents=True, exist_ok=True)
            self.state_path.write_bytes(data)
        except OSError:
            return False
        return True


class OutputParser:
    """Remove private markers and copy output plus the returning prompt."""

    def __init__(self, token: str, output_fd: int, clipboard: Clipboard) -> None:
        self.begin = f"\x1b]777;YCOPY;BEGIN;{token}\x07".encode()
        self.end_prefix = f"\x1b]777;YCOPY;END;{token};".encode()
        self.prompt_end = f"\x1b]777;YCOPY;PROMPT-END;{token}\x07".encode()
        self.output_fd = output_fd
        self.clipboard = clipboard
        self.pending = bytearray()
        self.active = False
        self.capture = bytearray()
        self.capture_tail = b""
        self.skip_visual = False
        self.overflow = False
        self.awaiting_prompt = False
        self.prompt = bytearray()
        self.command_status = 0
        self.echo_lines: list[tuple[int, bytes]] = []
        self.echo_partial = bytearray()
        self.echo_offset = 0
        self.echo_invalid = False

    def note_input(self, data: bytes, attrs: list | None) -> None:
        """Record complete canonical input lines for capture-only echo removal.

        The live PTY stream is never changed. Only an exact, unique match is
        removed; control/edit sequences and ambiguous matches stay untouched.
        """
        if not self.active or self.overflow:
            return
        if (attrs is None or not attrs[3] & termios.ICANON
                or not attrs[3] & termios.ECHO
                or not attrs[0] & termios.ICRNL
                or attrs[0] & (termios.IGNCR | termios.INLCR)
                or attrs[1] & (termios.OPOST | termios.ONLCR)
                != (termios.OPOST | termios.ONLCR)):
            self.echo_partial.clear()
            self.echo_invalid = True
            return
        for byte in data:
            if byte in (10, 13):
                if self.echo_partial and not self.echo_invalid:
                    if len(self.echo_lines) < 256:
                        self.echo_lines.append((self.echo_offset,
                                                bytes(self.echo_partial) + b"\r\n"))
                self.echo_partial.clear()
                self.echo_invalid = False
            elif byte >= 32 and byte != 127:
                if not self.echo_partial:
                    self.echo_offset = len(self.capture)
                if len(self.echo_partial) < 4095:
                    self.echo_partial.append(byte)
                else:
                    self.echo_invalid = True
            else:
                self.echo_invalid = True

    def without_input_echo(self, raw: bytes) -> bytes:
        spans = []
        for offset, echo in self.echo_lines:
            at = raw.find(echo, offset)
            if at < 0 or raw.find(echo, at + 1) >= 0:
                continue
            # Repeated candidates must never remove the same span twice.
            spans.append((at, at + len(echo)))
        spans = sorted(set(spans))
        # Keep overlapping candidates intact rather than risk deleting output.
        pieces = []
        cursor = 0
        i = 0
        while i < len(spans):
            start, end = spans[i]
            j = i + 1
            group_end = end
            while j < len(spans) and spans[j][0] < group_end:
                group_end = max(group_end, spans[j][1])
                j += 1
            if j == i + 1:
                pieces.append(raw[cursor:start])
                cursor = end
            i = j
        if not pieces:
            return raw
        pieces.append(raw[cursor:])
        return b"".join(pieces)

    def _begin_capture(self) -> None:
        # A bracketed multi-line paste can make Bash expand PS0 once for each
        # line while PROMPT_COMMAND emits only one END after the whole block.
        # Keep the existing capture so the pasted block remains one payload.
        if self.active:
            return
        self.active = True
        self.capture.clear()
        self.capture_tail = b""
        self.echo_lines.clear()
        self.echo_partial.clear()
        self.echo_invalid = False
        self.skip_visual = False
        self.overflow = False

    def _record_and_forward(self, data: bytes) -> None:
        if not data:
            return
        if self.awaiting_prompt:
            self.prompt.extend(data)
            return
        write_all(self.output_fd, data)
        if not self.active:
            return

        probe = self.capture_tail + data
        if contains_alt_screen_enable(probe):
            self.skip_visual = True
        if any(sequence in probe for sequence in GRAPHICS_SEQUENCES):
            self.skip_visual = True
        self.capture_tail = probe[-128:]

        if self.overflow:
            return
        room = MAX_CAPTURE_BYTES - len(self.capture)
        if len(data) > room:
            if room > 0:
                self.capture.extend(data[:room])
            self.overflow = True
            return
        self.capture.extend(data)

    def _end_capture(self, status: int) -> None:
        if not self.active:
            return
        self.active = False

        # PS1 ends with a private marker, so buffer its exact expansion until
        # the prompt is complete.  This keeps the notice above the real prompt.
        self.awaiting_prompt = True
        self.prompt.clear()
        self.command_status = status

    def _finish_prompt(self) -> None:
        if not self.awaiting_prompt:
            return
        self.awaiting_prompt = False
        prompt = bytes(self.prompt)
        self.prompt.clear()

        # Ctrl+C is an explicit cancel.  Full-screen/graphics commands and
        # unbounded output must not replace the text clipboard with garbage.
        # Input alone is not a cancel: it includes answers to command prompts,
        # typing ahead, and automatic replies sent by the terminal itself.
        text = None
        notice = None
        if self.command_status != 130 and not self.skip_visual and not self.overflow:
            raw_output = self.without_input_echo(bytes(self.capture))
            visible_output = strip_escape_sequences(raw_output)
            command_text = clipboard_text(raw_output)
            if command_text:
                text = clipboard_text(raw_output + prompt)
                cursor_at_line_start = visible_output.endswith((b"\n", b"\r"))
                if text:
                    notice = copied_notice(
                        text, cursor_at_line_start=cursor_at_line_start
                    )
            elif not visible_output:
                text = clipboard_text(b"No output\n" + prompt)
                if text:
                    notice = no_output_notice()
        if text and notice and self.clipboard.copy(text):
            write_all(self.output_fd, notice)
        write_all(self.output_fd, prompt)
        self.echo_lines.clear()
        self.echo_partial.clear()
        self.echo_invalid = False

    def _partial_marker_length(self) -> int:
        pending = bytes(self.pending)
        best = 0
        for marker in (self.begin, self.end_prefix, self.prompt_end):
            maximum = min(len(pending), len(marker) - 1)
            for size in range(maximum, 0, -1):
                if pending.endswith(marker[:size]):
                    best = max(best, size)
                    break
        return best

    def feed(self, data: bytes) -> None:
        self.pending.extend(data)

        while self.pending:
            begin_at = self.pending.find(self.begin)
            end_at = self.pending.find(self.end_prefix)
            prompt_end_at = self.pending.find(self.prompt_end)
            locations = [
                item for item in (begin_at, end_at, prompt_end_at) if item >= 0
            ]

            if not locations:
                keep = self._partial_marker_length()
                emit_length = len(self.pending) - keep
                if emit_length:
                    emitted = bytes(self.pending[:emit_length])
                    del self.pending[:emit_length]
                    self._record_and_forward(emitted)
                return

            marker_at = min(locations)
            if marker_at:
                emitted = bytes(self.pending[:marker_at])
                del self.pending[:marker_at]
                self._record_and_forward(emitted)

            if self.pending.startswith(self.begin):
                del self.pending[: len(self.begin)]
                self._begin_capture()
                continue

            if self.pending.startswith(self.prompt_end):
                del self.pending[: len(self.prompt_end)]
                self._finish_prompt()
                continue

            # END has a decimal status followed by BEL.  Wait for the complete
            # marker when a PTY read split it across chunks.
            suffix = self.pending[len(self.end_prefix) :]
            bell_at = suffix.find(b"\x07")
            if bell_at < 0:
                # A valid status is only 1-3 decimal digits.  Once the suffix
                # can no longer become a valid END marker, stop retaining it.
                if len(suffix) <= 3 and all(0x30 <= byte <= 0x39 for byte in suffix):
                    return
                self._record_and_forward(bytes(self.pending[:1]))
                del self.pending[:1]
                continue
            status_bytes = bytes(suffix[:bell_at])
            if not re.fullmatch(rb"[0-9]{1,3}", status_bytes):
                self._record_and_forward(bytes(self.pending[:1]))
                del self.pending[:1]
                continue
            consumed = len(self.end_prefix) + bell_at + 1
            del self.pending[:consumed]
            self._end_capture(int(status_bytes))

    def close(self, child_status: int | None) -> None:
        if self.pending:
            emitted = bytes(self.pending)
            self.pending.clear()
            self._record_and_forward(emitted)
        if self.active:
            # EOF without the private END marker is not a completed command
            # transaction (for example: `exit`).  Never overwrite clipboard.
            self.active = False
            self.capture.clear()
            self.capture_tail = b""
            self.skip_visual = False
            self.overflow = False
        if self.awaiting_prompt:
            # Do not swallow a partially received prompt during terminal exit.
            self.awaiting_prompt = False
            if self.prompt:
                write_all(self.output_fd, bytes(self.prompt))
                self.prompt.clear()


def child_exit_code(wait_status: int) -> int:
    if os.WIFEXITED(wait_status):
        return os.WEXITSTATUS(wait_status)
    if os.WIFSIGNALED(wait_status):
        return 128 + os.WTERMSIG(wait_status)
    return 1


def run_shell() -> int:
    if os.environ.get("YESKO_YCOPY_ACTIVE") == "1":
        print("YCOPY is already active.")
        return 0

    if not os.isatty(sys.stdin.fileno()) or not os.isatty(sys.stdout.fileno()):
        print("YCOPY: run this command inside an interactive terminal.", file=sys.stderr)
        return 64

    if shutil.which("bash") is None:
        print("YCOPY: bash is required.", file=sys.stderr)
        return 69

    token = secrets.token_hex(16)
    temp_dir = tempfile.mkdtemp(prefix="yesko-ycopy-")
    rc_path = os.path.join(temp_dir, "bashrc")
    Path(rc_path).write_text(shell_rc(token), encoding="utf-8")

    child_pid = -1
    master_fd = -1
    old_terminal = termios.tcgetattr(sys.stdin.fileno())
    child_wait_status: int | None = None
    closing_signal = 0

    try:
        child_pid, master_fd = os.forkpty()
        if child_pid == 0:
            set_parent_death_signal()
            os.environ["YESKO_YCOPY_ACTIVE"] = "1"
            os.execvpe(
                "bash",
                ["bash", "--noprofile", "--rcfile", rc_path, "-i"],
                os.environ,
            )
            os._exit(127)

        copy_window_size(sys.stdin.fileno(), master_fd)
        clipboard = Clipboard(sys.stdout.fileno())
        parser = OutputParser(token, sys.stdout.fileno(), clipboard)

        resize_needed = False

        def handle_resize(_signum: int, _frame: object) -> None:
            nonlocal resize_needed
            resize_needed = True

        def handle_close(signum: int, _frame: object) -> None:
            nonlocal closing_signal
            closing_signal = signum

        previous_handlers: dict[int, object] = {}
        for sig, handler in (
            (signal.SIGWINCH, handle_resize),
            (signal.SIGHUP, handle_close),
            (signal.SIGTERM, handle_close),
            (signal.SIGINT, handle_close),
            (signal.SIGQUIT, handle_close),
        ):
            previous_handlers[sig] = signal.signal(sig, handler)

        tty.setraw(sys.stdin.fileno(), when=termios.TCSANOW)
        os.set_blocking(master_fd, False)
        input_queue = ByteQueue()

        stdin_open = True
        while True:
            if closing_signal:
                break
            if resize_needed:
                copy_window_size(sys.stdin.fileno(), master_fd)
                resize_needed = False

            watched = [master_fd]
            if stdin_open and input_queue.size < MAX_IO_QUEUE_BYTES:
                watched.append(sys.stdin.fileno())
            writable = [master_fd] if input_queue else []
            try:
                readable, writable_ready, _ = select.select(
                    watched, writable, [], 0.5
                )
            except InterruptedError:
                continue

            if master_fd in readable:
                try:
                    output = os.read(master_fd, READ_SIZE)
                except BlockingIOError:
                    output = None
                except OSError as error:
                    if error.errno == errno.EIO:
                        output = b""
                    else:
                        raise
                if output == b"":
                    break
                if output:
                    parser.feed(output)

            if stdin_open and sys.stdin.fileno() in readable:
                incoming = os.read(sys.stdin.fileno(), READ_SIZE)
                if not incoming:
                    stdin_open = False
                else:
                    input_queue.append(incoming)

            if master_fd in writable_ready and input_queue:
                try:
                    outgoing = input_queue.first()
                    attrs = None
                    if parser.active:
                        try:
                            attrs = termios.tcgetattr(master_fd)
                        except (OSError, termios.error):
                            pass
                    written = os.write(master_fd, outgoing)
                    if written > 0 and parser.active:
                        parser.note_input(bytes(outgoing[:written]), attrs)
                except (BlockingIOError, InterruptedError):
                    written = 0
                except OSError as error:
                    if error.errno == errno.EIO:
                        break
                    raise
                if written > 0:
                    input_queue.consume(written)

            finished_pid, status = os.waitpid(child_pid, os.WNOHANG)
            if finished_pid == child_pid:
                child_wait_status = status
                break

        if child_wait_status is None:
            try:
                finished_pid, status = os.waitpid(child_pid, os.WNOHANG)
                if finished_pid == child_pid:
                    child_wait_status = status
            except ChildProcessError:
                pass

        exit_code = (
            child_exit_code(child_wait_status) if child_wait_status is not None else None
        )
        parser.close(exit_code)

        for sig, previous in previous_handlers.items():
            signal.signal(sig, previous)

    finally:
        try:
            termios.tcsetattr(sys.stdin.fileno(), termios.TCSAFLUSH, old_terminal)
        except OSError:
            # The tty can already be gone after its terminal window closes.
            pass

        if master_fd >= 0:
            try:
                os.close(master_fd)
            except OSError:
                pass

        if child_pid > 0 and (closing_signal or child_wait_status is None):
            terminate_session(child_pid)

        if child_pid > 0 and child_wait_status is None:
            deadline = time.monotonic() + 0.50
            while time.monotonic() < deadline:
                try:
                    finished_pid, status = os.waitpid(child_pid, os.WNOHANG)
                except (ChildProcessError, OSError):
                    break
                if finished_pid == child_pid:
                    child_wait_status = status
                    break
                time.sleep(0.02)

        shutil.rmtree(temp_dir, ignore_errors=True)

    if closing_signal:
        return 128 + closing_signal
    if child_wait_status is None:
        return 1
    return child_exit_code(child_wait_status)


if __name__ == "__main__":
    try:
        raise SystemExit(run_shell())
    except KeyboardInterrupt:
        raise SystemExit(130)
