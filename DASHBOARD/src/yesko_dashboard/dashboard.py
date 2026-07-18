#!/usr/bin/env python3
"""TERMINAL-DASHBOARD launcher."""

from __future__ import annotations

import contextlib
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import termios
import time
import tty
from pathlib import Path

try:
    from .branding import (
        KittyPet,
        PET_MENU_POSES,
        PET_PLACE,
        PET_POSES,
        branded_page,
        kitty_pet_command,
        render_brand,
    )
except ImportError:
    from branding import (  # type: ignore[no-redef]
        KittyPet,
        PET_MENU_POSES,
        PET_PLACE,
        PET_POSES,
        branded_page,
        kitty_pet_command,
        render_brand,
    )


PROJECT_ROOT = Path(
    os.environ.get(
        "TERMINAL_DASHBOARD_ROOT",
        Path(__file__).resolve().parents[2],
    )
)
WORKSPACE_ROOT = PROJECT_ROOT.parent

TEXT_HOTKEYS_PROJECT = WORKSPACE_ROOT / "TERMINAL-HOTKEYS"
TOUCHPAD_PROJECT = WORKSPACE_ROOT / "TOUCHPAD-GESTURES"
YOUTUBE_DOWNLOADER_PROJECT = WORKSPACE_ROOT / "YOUTUBE-DOWNLOADER"
BATTERY_PROJECT = WORKSPACE_ROOT / "BATTERY-CONTROL"
CANVAS_TREE_UPDATER_PROJECT = WORKSPACE_ROOT / "CANVAS-TREE-UPDATER"
SYSTEM_DOCTOR_PROJECT = WORKSPACE_ROOT / "SYSTEM-DOCTOR"
SYNCTHING_PROJECT = WORKSPACE_ROOT / "SYNCTHING-MANAGER"

HOTKEY_MODULE = TEXT_HOTKEYS_PROJECT / "lib" / "yesko" / "hotkey.py"
TOUCHPAD_TOOL = TOUCHPAD_PROJECT / "bin" / "tpg"
YT_TOOL = YOUTUBE_DOWNLOADER_PROJECT / "bin" / "ytd"
BATTERY_TOOL = BATTERY_PROJECT / "bin" / "bat"
CANVAS_TOOL = CANVAS_TREE_UPDATER_PROJECT / "ctu"
DOCTOR_TOOL = SYSTEM_DOCTOR_PROJECT / "bin" / "doc"
SYNC_TOOL = SYNCTHING_PROJECT / "bin" / "syn"
CANVAS_PATH = Path("/mnt/work/obsidian/YESKO File Map.canvas")
YESKO_AUDIO = PROJECT_ROOT / (
    "CHAINSAW MAN Himeno death OST ｜ SWEET DREAMS SONG ｜ EMOTIONAL OST ｜ "
    "NO COPYRIGHT SONGS [HS8qE41aZYA].m4a"
)
AI_PORTAL_OPTIONS = (
    ("1", "CODEX", "codex", "Default Codex profile"),
    ("2", "CODEX-1", "codex1", "Codex profile 1"),
    ("3", "GEMINI", "gemini", "Google Gemini CLI"),
    ("4", "HERMES", "hermes", "Hermes Agent CLI"),
)
AI_PORTAL_POSES = ("heart", "side", "question", "wave")

CSI = "\x1b["
RESET = f"{CSI}0m"
BOLD = f"{CSI}1m"
DIM = f"{CSI}2m"
CYAN = f"{CSI}36m"
RED = f"{CSI}31m"
GREEN = f"{CSI}32m"
YELLOW = f"{CSI}33m"
ANSI_RE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")

class DashboardError(RuntimeError):
    pass


class ExitRequested(RuntimeError):
    pass


class SessionAudio:
    """One music process for the lifetime of an interactive YESKO session."""

    def __init__(self, audio_path: Path) -> None:
        self.audio_path = audio_path
        self.process: subprocess.Popen[bytes] | None = None

    def start(self) -> None:
        if os.environ.get("YESKO_AUDIO_DISABLE") == "1":
            return
        if not self.audio_path.is_file() or shutil.which("mpv") is None:
            return
        try:
            self.process = subprocess.Popen(
                [
                    "mpv",
                    "--no-video",
                    "--no-terminal",
                    "--really-quiet",
                    "--keep-open=no",
                    str(self.audio_path),
                ],
                stdin=subprocess.DEVNULL,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
            )
        except OSError:
            self.process = None

    def stop(self) -> None:
        if self.process is None or self.process.poll() is not None:
            return
        self.process.terminate()
        try:
            self.process.wait(timeout=1)
        except subprocess.TimeoutExpired:
            self.process.kill()
            self.process.wait(timeout=1)


def visible_width(text: str) -> int:
    return len(ANSI_RE.sub("", text))


def truncate_ansi(text: str, width: int) -> str:
    if width <= 0:
        return ""

    if visible_width(text) <= width:
        return text

    ellipsis = "." * min(3, width)
    content_width = width - len(ellipsis)
    rendered: list[str] = []
    visible = 0
    position = 0

    while position < len(text) and visible < content_width:
        escape = ANSI_RE.match(text, position)
        if escape is not None:
            rendered.append(escape.group())
            position = escape.end()
            continue

        rendered.append(text[position])
        visible += 1
        position += 1

    return "".join(rendered) + ellipsis + RESET


class Terminal:
    def __init__(self) -> None:
        self.fd = sys.stdin.fileno()
        self.original: list[int] | None = None
        self.active = False
        self.buffer = bytearray()
        self.pet = KittyPet()
        self.resize_read_fd: int | None = None
        self.resize_write_fd: int | None = None
        self.previous_sigwinch: object | None = None
        self.resize_pending = False

    def __enter__(self) -> "Terminal":
        if not sys.stdin.isatty() or not sys.stdout.isatty():
            raise DashboardError("TERMINAL-DASHBOARD needs an interactive terminal.")

        self.original = termios.tcgetattr(self.fd)
        self.resize_read_fd, self.resize_write_fd = os.pipe2(
            os.O_NONBLOCK | os.O_CLOEXEC
        )
        self.previous_sigwinch = signal.getsignal(signal.SIGWINCH)
        signal.signal(signal.SIGWINCH, self._notify_resize)
        self.enter_raw()
        return self

    def __exit__(self, *_: object) -> None:
        try:
            self.leave_raw()
        finally:
            if self.previous_sigwinch is not None:
                signal.signal(signal.SIGWINCH, self.previous_sigwinch)

            for fd in (self.resize_read_fd, self.resize_write_fd):
                if fd is not None:
                    os.close(fd)

            self.resize_read_fd = None
            self.resize_write_fd = None

    def _notify_resize(self, _signum: int, _frame: object) -> None:
        if self.resize_write_fd is None:
            return

        try:
            os.write(self.resize_write_fd, b"r")
        except (BlockingIOError, OSError):
            pass

    def _drain_resize_events(self) -> None:
        if self.resize_read_fd is None:
            return

        while True:
            try:
                if not os.read(self.resize_read_fd, 4096):
                    return
            except BlockingIOError:
                return

    def enter_raw(self) -> None:
        if self.active:
            return

        if self.original is None:
            self.original = termios.tcgetattr(self.fd)

        tty.setraw(self.fd)
        self.write("\x1b[?1049h\x1b[?25l\x1b[?2004h")
        self.active = True

    def leave_raw(self) -> None:
        if not self.active:
            return

        self.clear_pet()
        self.write(f"{RESET}\x1b[?2004l\x1b[?25h\x1b[?1049l")

        if self.original is not None:
            termios.tcsetattr(self.fd, termios.TCSADRAIN, self.original)

        self.active = False
        self.buffer.clear()

    @contextlib.contextmanager
    def cooked(self):
        self.leave_raw()
        try:
            yield
        finally:
            self.enter_raw()

    @staticmethod
    def write(text: str) -> None:
        sys.stdout.write(text)
        sys.stdout.flush()

    @staticmethod
    def size() -> tuple[int, int]:
        size = shutil.get_terminal_size((90, 28))
        return size.lines, size.columns

    @staticmethod
    def supports_pet(height: int, width: int, image_path: Path) -> bool:
        return KittyPet.supported(height, width, image_path)

    def clear_pet(self) -> None:
        self.pet.clear()

    def show_pet(self, image_path: Path) -> None:
        height, width = self.size()
        self.pet.show_path(image_path, height, width)

    def draw(
        self,
        lines: list[str],
        *,
        pet_path: Path | None = None,
        footer_lines: int | None = None,
    ) -> None:
        height, width = self.size()
        rendered: list[str] = []

        self.clear_pet()

        if footer_lines is None:
            footer_lines = 0
            for index in range(len(lines) - 1, -1, -1):
                plain = ANSI_RE.sub("", lines[index])
                if "Esc" in plain or "←" in plain:
                    footer_lines = len(lines) - index
                    break

        if footer_lines:
            footer = lines[-footer_lines:]
            body = lines[:-footer_lines]
            divider = f"{DIM}{'─' * max(1, width)}{RESET}"
            body = body[: max(0, height - len(footer) - 1)]
            lines = [
                *body,
                *("" for _ in range(max(0, height - len(body) - len(footer) - 1))),
                divider,
                *footer,
            ]
        else:
            lines = lines[:height]

        for line in lines:
            if visible_width(line) > width:
                line = truncate_ansi(line, width)
            rendered.append(line)

        self.write("\x1b[2J\x1b[H" + "\r\n".join(rendered) + RESET)

        if pet_path is not None and self.supports_pet(height, width, pet_path):
            self.show_pet(pet_path)
            self.write("\x1b[H" + "\r\n".join(rendered) + RESET)

    def _read_more(self, timeout: float | None = None) -> str:
        read_fds = [self.fd]
        if self.resize_read_fd is not None:
            read_fds.append(self.resize_read_fd)

        ready, _, _ = select.select(read_fds, [], [], timeout)
        if not ready:
            return "timeout"

        if self.resize_read_fd in ready:
            self._drain_resize_events()
            return "resize"

        data = os.read(self.fd, 64)
        if not data:
            raise EOFError

        self.buffer.extend(data)
        return "input"

    def read_event(self) -> tuple[str, str]:
        if self.resize_pending:
            self.resize_pending = False
            return "resize", ""

        while not self.buffer:
            if self._read_more() == "resize":
                return "resize", ""

        known = (
            (b"\x1b[A", "up"),
            (b"\x1b[B", "down"),
            (b"\x1b[C", "right"),
            (b"\x1b[D", "left"),
        )

        for sequence, name in known:
            if self.buffer.startswith(sequence):
                del self.buffer[: len(sequence)]
                return name, ""

        byte = self.buffer[0]

        if byte == 0x1B:
            if len(self.buffer) == 1:
                deadline = time.monotonic() + 0.04
                while len(self.buffer) == 1:
                    status = self._read_more(max(0.0, deadline - time.monotonic()))
                    if status == "resize":
                        self.resize_pending = True
                        continue
                    break

            for sequence, name in known:
                if self.buffer.startswith(sequence):
                    del self.buffer[: len(sequence)]
                    return name, ""

            del self.buffer[0]
            raise ExitRequested

        del self.buffer[0]

        if byte in (0x0D, 0x0A):
            return "enter", ""

        if byte == 0x03:
            raise ExitRequested

        if 0x20 <= byte <= 0x7E:
            return "text", chr(byte)

        return "control", ""


def tool_env() -> dict[str, str]:
    env = os.environ.copy()
    env["TERMINAL_DASHBOARD"] = "1"
    source_path = str(PROJECT_ROOT / "src")
    existing_pythonpath = env.get("PYTHONPATH")
    env["PYTHONPATH"] = (
        source_path
        if not existing_pythonpath
        else source_path + os.pathsep + existing_pythonpath
    )
    return env


def hotkey_command(*args: str) -> list[str]:
    return [sys.executable, str(HOTKEY_MODULE), *args]


def run_tool(
    command: list[str],
    *,
    env: dict[str, str] | None = None,
    check: bool = False,
) -> int:
    try:
        result = subprocess.run(
            command,
            env=env,
            check=False,
        )
    except OSError as error:
        print(f"DASHBOARD: could not run {command[0]}: {error}", file=sys.stderr)
        return 127

    if check and result.returncode:
        raise DashboardError(
            f"Command failed with exit code {result.returncode}: {' '.join(command)}"
        )

    return result.returncode


def run_captured(
    command: list[str],
    *,
    env: dict[str, str] | None = None,
) -> tuple[int, list[str]]:
    try:
        result = subprocess.run(
            command,
            env=env,
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
    except OSError as error:
        return 127, [f"DASHBOARD: could not run {command[0]}: {error}"]

    return result.returncode, result.stdout.splitlines()


def wait_for_enter() -> None:
    if not sys.stdin.isatty():
        return

    _height, width = shutil.get_terminal_size((90, 28))
    sys.stdout.write(
        f"\n{DIM}{'─' * max(1, width)}{RESET}\n"
        "Enter/→ Continue   ← Back   Esc Exit"
    )
    sys.stdout.flush()

    fd = sys.stdin.fileno()
    original = termios.tcgetattr(fd)

    try:
        tty.setraw(fd)

        while True:
            byte = os.read(fd, 1)

            if byte in {b"\r", b"\n"}:
                return

            if byte == b"\x03":
                raise ExitRequested

            if byte != b"\x1b":
                continue

            sequence = bytearray(byte)
            deadline = time.monotonic() + 0.06

            while time.monotonic() < deadline:
                ready, _, _ = select.select(
                    [fd],
                    [],
                    [],
                    max(
                        0.0,
                        deadline - time.monotonic(),
                    ),
                )

                if not ready:
                    break

                sequence.extend(os.read(fd, 8))

                if (
                    sequence.startswith(b"\x1b[C")
                    or sequence.startswith(b"\x1bOC")
                    or sequence.startswith(b"\x1b[D")
                    or sequence.startswith(b"\x1bOD")
                ):
                    return

            raise ExitRequested
    finally:
        termios.tcsetattr(
            fd,
            termios.TCSADRAIN,
            original,
        )
        sys.stdout.write("\n")
        sys.stdout.flush()


class Dashboard:
    def __init__(self, terminal: Terminal) -> None:
        self.terminal = terminal
        self.session_audio = SessionAudio(YESKO_AUDIO)

    def run_cooked(
        self,
        title: str,
        command: list[str],
        *,
        env: dict[str, str] | None = None,
        pet_pose: str = "idle",
        branded: bool = True,
    ) -> None:
        with self.terminal.cooked():
            try:
                if branded:
                    lines = branded_page(
                        [
                            f"  {BOLD}{CYAN}{title}{RESET}",
                            "",
                        ]
                    )
                    self.terminal.write(
                        "\x1b[2J\x1b[H" + "\r\n".join(lines) + RESET
                    )
                    height, width = self.terminal.size()
                    self.terminal.pet.show(pet_pose, height, width)
                    self.terminal.write(f"\x1b[{len(lines) + 1};1H")

                child_env = (env or os.environ.copy()).copy()
                child_env["YESKO_DASHBOARD_CHILD"] = "1"
                code = run_tool(command, env=child_env)

                if code == 129:
                    return

                if code == 130:
                    raise ExitRequested

                if code:
                    print()
                    print(f"{RED}Command exited with code {code}.{RESET}")

                wait_for_enter()
            finally:
                self.terminal.clear_pet()

    def run_ai_command(self, command: str) -> None:
        with self.terminal.cooked():
            code = run_tool([command])
            if code not in {0, 130}:
                print()
                print(f"{RED}{command} exited with code {code}.{RESET}")
                wait_for_enter()

    def run_doctor(self) -> None:
        self.run_output_viewer(
            "SYSTEM-DOCTOR",
            [str(DOCTOR_TOOL)],
            pet_pose="question",
        )

    def run_output_viewer(
        self,
        title: str,
        command: list[str],
        *,
        env: dict[str, str] | None = None,
        pet_pose: str = "idle",
    ) -> None:
        code, output = run_captured(command, env=env)

        while output and not ANSI_RE.sub("", output[0]).strip():
            output.pop(0)
        if output and ANSI_RE.sub("", output[0]).strip() == title:
            output.pop(0)
        while output and not ANSI_RE.sub("", output[0]).strip():
            output.pop(0)

        if code:
            output.extend(["", f"{RED}Command exited with code {code}.{RESET}"])
        if not output:
            output = [f"{DIM}No output.{RESET}"]

        offset = 0
        while True:
            height, _width = self.terminal.size()
            body_height = max(1, height - 15)
            max_offset = max(0, len(output) - body_height)
            offset = min(offset, max_offset)
            visible = output[offset : offset + body_height]
            position = f"{offset + 1}-{offset + len(visible)}/{len(output)}"
            lines = branded_page(
                [
                    f"  {CYAN}{BOLD}{title}{RESET}",
                    "",
                    *visible,
                    "",
                    (
                        f"  {DIM}↑/↓ Scroll   ←/Enter Back   "
                        f"{position}   Esc Exit{RESET}"
                    ),
                ]
            )
            self.terminal.draw(lines, pet_path=PET_POSES[pet_pose])
            event, _value = self.terminal.read_event()

            if event == "up":
                offset = max(0, offset - 1)
            elif event == "down":
                offset = min(max_offset, offset + 1)
            elif event in {"left", "right", "enter"}:
                return

    def main_menu(self) -> None:
        selected = 0

        tool_options = [
            ("1", "TERMINAL-HOTKEYS", "thk", "Manage Alt text hotkeys"),
            ("2", "TOUCHPAD-GESTURES", "tpg", "Manage touchpad gestures"),
            ("3", "YOUTUBE-DOWNLOADER", "ytd", "Download video and audio"),
            ("4", "BATTERY-CONTROL", "bat", "Manage charge thresholds"),
            ("5", "CANVAS-TREE-UPDATER", "ctu", "Refresh Obsidian file map"),
            ("6", "SYNCTHING-MANAGER", "syn", "Manage local Syncthing"),
        ]
        portal_options = [("7", "AI", "portal", "Open installed AI CLIs")]
        options = [*tool_options, *portal_options]
        option_numbers = {number: index for index, (number, *_rest) in enumerate(options)}

        while True:
            lines = [
                *render_brand(),
                "",
                f"  {CYAN}{BOLD}TERMINAL-DASHBOARD{RESET}",
                "",
                f"  {DIM}     {'Terminal Name':<20} {'CLI command':<11} Description{RESET}",
                f"  {DIM}     {'─' * 20} {'─' * 11} {'─' * 27}{RESET}",
            ]

            for index, (number, label, cli_command, description) in enumerate(tool_options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM

                lines.append(
                    f"  {style}{marker} {number}  "
                    f"{label:<20} {cli_command:<11} {description}{RESET}"
                )

            lines.extend(
                [
                    "",
                    f"  {CYAN}{BOLD}PORTAL{RESET}",
                    "",
                    f"  {DIM}     {'Terminal Name':<20} {'CLI command':<11} Description{RESET}",
                    f"  {DIM}     {'─' * 20} {'─' * 11} {'─' * 27}{RESET}",
                ]
            )

            portal_offset = len(tool_options)
            for portal_index, (number, label, cli_command, description) in enumerate(
                portal_options
            ):
                index = portal_offset + portal_index
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(
                    f"  {style}{marker} {number}  "
                    f"{label:<20} {cli_command:<11} {description}{RESET}"
                )

            lines.extend(
                [
                    f"  {DIM}↑/↓ Select   Enter/→ Open   D Doctor   Esc Exit{RESET}",
                ]
            )

            self.terminal.draw(
                lines,
                pet_path=PET_MENU_POSES[selected],
                footer_lines=1,
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in option_numbers:
                selected = option_numbers[value]
                self.open_option(selected)
            elif event == "text" and value.lower() == "d":
                self.run_doctor()
            elif event in {"enter", "right"}:
                self.open_option(selected)
            elif event == "escape":
                return

    def open_option(self, selected: int) -> None:
        if selected == 0:
            self.run_cooked(
                "TERMINAL-HOTKEYS",
                hotkey_command(),
                env=tool_env(),
                pet_pose="shy",
                branded=False,
            )
        elif selected == 1:
            self.run_cooked(
                "TOUCHPAD-GESTURES",
                [str(TOUCHPAD_TOOL)],
                env=tool_env(),
                pet_pose="sitting",
                branded=False,
            )
        elif selected == 2:
            self.run_cooked(
                "YOUTUBE-DOWNLOADER",
                [str(YT_TOOL)],
                env=tool_env(),
                pet_pose="wave",
                branded=False,
            )
        elif selected == 3:
            self.battery_menu()
        elif selected == 4:
            self.run_cooked(
                "CANVAS-TREE-UPDATER",
                [str(CANVAS_TOOL), str(CANVAS_PATH)],
                pet_pose="celebrate",
            )
        elif selected == 5:
            self.run_cooked(
                "SYNCTHING-MANAGER",
                [str(SYNC_TOOL)],
                env=tool_env(),
                pet_pose="sitting",
                branded=False,
            )
        elif selected == 6:
            self.ai_menu()

    def battery_menu(self) -> None:
        selected = 0

        options = [
            ("1", "Status", "Show current thresholds"),
            ("2", "Charge to 100%", "Start 95% · Stop 100%"),
            ("3", "Safe limit 80%", "Start 75% · Stop 80%"),
        ]

        while True:
            lines = branded_page(
                [
                    f"  {CYAN}{BOLD}BATTERY-CONTROL{RESET}",
                    "",
                ]
            )

            for index, (number, label, description) in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM

                lines.append(
                    f"  {style}{marker} {number}  "
                    f"{label:<18} {description}{RESET}"
                )

            lines.extend(
                [
                    "",
                    f"  {DIM}↑/↓ Select   Enter/→ Run   ← Back   Esc Exit{RESET}",
                ]
            )

            self.terminal.draw(lines, pet_path=PET_POSES["wave"])
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {"1", "2", "3"}:
                selected = int(value) - 1
                self.run_battery_action(selected)
            elif event in {"enter", "right"}:
                self.run_battery_action(selected)
            elif event == "left":
                return

    def ai_menu(self) -> None:
        selected = 0

        while True:
            lines = branded_page(
                [
                    f"  {CYAN}{BOLD}AI{RESET}",
                    "",
                    f"  {DIM}     {'Name':<12} {'CLI command':<12} Description{RESET}",
                    f"  {DIM}     {'─' * 12} {'─' * 12} {'─' * 23}{RESET}",
                ]
            )

            for index, (number, label, command, description) in enumerate(
                AI_PORTAL_OPTIONS
            ):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(
                    f"  {style}{marker} {number}  "
                    f"{label:<12} {command:<12} {description}{RESET}"
                )

            lines.extend(
                [
                    "",
                    f"  {DIM}↑/↓ Select   Enter/→ Open   ← Back   Esc Exit{RESET}",
                ]
            )

            self.terminal.draw(
                lines,
                pet_path=PET_POSES[AI_PORTAL_POSES[selected]],
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(AI_PORTAL_OPTIONS)
            elif event == "down":
                selected = (selected + 1) % len(AI_PORTAL_OPTIONS)
            elif event == "text" and value in {"1", "2", "3", "4"}:
                selected = int(value) - 1
                self.run_ai_command(AI_PORTAL_OPTIONS[selected][2])
            elif event in {"enter", "right"}:
                self.run_ai_command(AI_PORTAL_OPTIONS[selected][2])
            elif event == "left":
                return

    def run_battery_action(self, selected: int) -> None:
        action = ("status", "on", "off")[selected]
        labels = (
            "Battery status",
            "Charge to 100%",
            "Return to safe 80%",
        )

        self.run_cooked(
            f"BATTERY-CONTROL · {labels[selected]}",
            [str(BATTERY_TOOL), action],
            pet_pose="wave",
        )


def print_help() -> None:
    print(
        """usage: yesko

TERMINAL-DASHBOARD

Open the dashboard to discover and launch its components.

direct terminal commands:
  thk    TERMINAL-HOTKEYS
  tpg    TOUCHPAD-GESTURES
  ytd    YOUTUBE-DOWNLOADER
  bat    BATTERY-CONTROL
  ctu    CANVAS-TREE-UPDATER
  doc    SYSTEM-DOCTOR
  syn    SYNCTHING-MANAGER

AI portal routes (no wrapper commands are created):
  codex
  codex1
  gemini
  hermes
"""
    )


def self_test() -> int:
    assert hotkey_command("--list") == [
        sys.executable,
        str(HOTKEY_MODULE),
        "--list",
    ]
    assert TOUCHPAD_TOOL.name == "tpg"
    assert len(render_brand()) == 8
    assert len(PET_POSES) == 10
    assert len(PET_MENU_POSES) == 7
    assert all(path.is_file() for path in PET_POSES.values())
    assert kitty_pet_command(PET_POSES["idle"])[-1] == str(PET_POSES["idle"])
    assert PET_PLACE == "18x8@47x1"
    truncated = truncate_ansi(f"{CYAN}{BOLD}selected line{RESET}", 8)
    assert truncated.startswith(f"{CYAN}{BOLD}")
    assert truncated.endswith(RESET)
    assert visible_width(truncated) == 8
    assert YT_TOOL.name == "ytd"
    assert BATTERY_TOOL.name == "bat"
    assert CANVAS_TOOL.name == "ctu"
    assert DOCTOR_TOOL.name == "doc"
    assert SYNC_TOOL.name == "syn"
    assert YESKO_AUDIO.suffix == ".m4a"
    assert YESKO_AUDIO.is_file()
    assert tool_env()["TERMINAL_DASHBOARD"] == "1"
    assert str(PROJECT_ROOT / "src") in tool_env()["PYTHONPATH"].split(os.pathsep)
    assert tuple(option[2] for option in AI_PORTAL_OPTIONS) == (
        "codex",
        "codex1",
        "gemini",
        "hermes",
    )
    assert len(AI_PORTAL_POSES) == len(AI_PORTAL_OPTIONS)

    print("PASS: TERMINAL-DASHBOARD self-test")
    return 0


def exec_command(command: list[str], *, env: dict[str, str] | None = None) -> int:
    if not command:
        return 1

    executable = command[0]

    try:
        os.execvpe(executable, command, env or os.environ.copy())
    except OSError as error:
        print(f"DASHBOARD: could not run {executable}: {error}", file=sys.stderr)
        return 127


def main() -> int:
    args = sys.argv[1:]

    if not args:
        old_handlers = {
            signum: signal.getsignal(signum)
            for signum in (
                signal.SIGINT,
                signal.SIGTERM,
                signal.SIGHUP,
            )
        }

        def stop_cleanly(_signum: int, _frame: object) -> None:
            raise KeyboardInterrupt

        for signum in old_handlers:
            signal.signal(signum, stop_cleanly)

        try:
            with Terminal() as terminal:
                dashboard = Dashboard(terminal)
                dashboard.session_audio.start()
                try:
                    dashboard.main_menu()
                finally:
                    dashboard.session_audio.stop()
        except (KeyboardInterrupt, ExitRequested):
            return 130
        except (DashboardError, EOFError) as error:
            print(f"DASHBOARD: {error}", file=sys.stderr)
            return 1
        finally:
            for signum, handler in old_handlers.items():
                signal.signal(signum, handler)

        return 0

    command, *rest = args

    if command in {"-h", "--help", "help"}:
        print_help()
        return 0

    if command == "--self-test":
        return self_test()

    print(f"DASHBOARD: unknown command: {command}", file=sys.stderr)
    print("Run 'yesko --help' for usage.", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
