#!/usr/bin/env python3
"""TERMINAL-DASHBOARD launcher."""

from __future__ import annotations

import contextlib
import json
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
from dataclasses import dataclass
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
    from .errors import DashboardError
    from .paths import (
        BATTERY_TOOL,
        DNS_TOOL,
        DOCTOR_TOOL,
        FLOATING_LYRICS_STATE_PATH,
        HOTKEY_MODULE,
        OTHER_CHECKLIST_PATH,
        PROJECT_ROOT,
        SUDO_SESSION_TOOL,
        SYNCTHING_WEB_GUI,
        TOUCHPAD_TOOL,
        WALLPAPER_CONTROL_PROJECT,
        WALLPAPER_TOOL,
        YESKO_AUDIO,
        YT_TOOL,
        ZUGEER_ALIGN_TOOL,
    )
    from .registry import ROOT_MENU
    from .services.audio import SessionAudio
    from .services.launcher import exec_command, run_captured, run_tool, tool_env
    from .ui import (
        MenuItem,
        TableItem,
        help_lines,
        menu_detail_lines,
        menu_lines,
        nav_footer,
        page_header,
        status_line,
        symbol,
        table_section,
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
    from errors import DashboardError  # type: ignore[no-redef]
    from paths import (  # type: ignore[no-redef]
        BATTERY_TOOL,
        DNS_TOOL,
        DOCTOR_TOOL,
        FLOATING_LYRICS_STATE_PATH,
        HOTKEY_MODULE,
        OTHER_CHECKLIST_PATH,
        PROJECT_ROOT,
        SUDO_SESSION_TOOL,
        SYNCTHING_WEB_GUI,
        TOUCHPAD_TOOL,
        WALLPAPER_CONTROL_PROJECT,
        WALLPAPER_TOOL,
        YESKO_AUDIO,
        YT_TOOL,
        ZUGEER_ALIGN_TOOL,
    )
    from registry import ROOT_MENU  # type: ignore[no-redef]
    from services.audio import SessionAudio  # type: ignore[no-redef]
    from services.launcher import (  # type: ignore[no-redef]
        exec_command,
        run_captured,
        run_tool,
        tool_env,
    )
    from ui import (  # type: ignore[no-redef]
        MenuItem,
        TableItem,
        help_lines,
        menu_detail_lines,
        menu_lines,
        nav_footer,
        page_header,
        status_line,
        symbol,
        table_section,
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

@dataclass
class OtherChecklistItem:
    label: str
    checked: bool = False


class ExitRequested(RuntimeError):
    pass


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
        above_divider_lines: int = 0,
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
            before_footer = lines[:-footer_lines]
            above_divider = (
                before_footer[-above_divider_lines:] if above_divider_lines else []
            )
            body = (
                before_footer[:-above_divider_lines]
                if above_divider_lines
                else before_footer
            )
            divider = f"{DIM}{'─' * max(1, width)}{RESET}"
            body = body[: max(0, height - len(above_divider) - len(footer) - 1)]
            lines = [
                *body,
                *(
                    ""
                    for _ in range(
                        max(0, height - len(body) - len(above_divider) - len(footer) - 1)
                    )
                ),
                *above_divider,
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
            (b"\x1b[3~", "delete"),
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


def hotkey_command(*args: str) -> list[str]:
    return [sys.executable, str(HOTKEY_MODULE), *args]


def load_other_checklist(path: Path = OTHER_CHECKLIST_PATH) -> list[OtherChecklistItem]:
    """Load user-owned small settings without treating the state as code."""
    if not path.exists():
        return []

    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise DashboardError(f"OTHER checklist уншиж чадсангүй: {error}") from error

    raw_items = payload.get("items") if isinstance(payload, dict) else None
    if not isinstance(raw_items, list):
        raise DashboardError("OTHER checklist-ийн items жагсаалт буруу байна.")

    items: list[OtherChecklistItem] = []
    for entry in raw_items:
        if not isinstance(entry, dict) or not isinstance(entry.get("label"), str):
            raise DashboardError("OTHER checklist-ийн нэг мөр буруу байна.")
        label = entry["label"].strip()
        if not label:
            raise DashboardError("OTHER checklist-д хоосон нэр байж болохгүй.")
        items.append(OtherChecklistItem(label, bool(entry.get("checked", False))))
    return items


def save_other_checklist(
    items: list[OtherChecklistItem],
    path: Path = OTHER_CHECKLIST_PATH,
) -> None:
    """Atomically save mutable personal checklist state inside the project."""
    payload = {
        "items": [
            {"label": item.label, "checked": item.checked}
            for item in items
        ]
    }
    temporary_path = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary_path.write_text(
            json.dumps(payload, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        temporary_path.replace(path)
    except OSError as error:
        with contextlib.suppress(OSError):
            temporary_path.unlink()
        raise DashboardError(f"OTHER checklist хадгалж чадсангүй: {error}") from error


FLOATING_LYRICS_DEFAULTS: dict[str, object] = {
    "visible": False,
    "screen": "",
    "transparentBackground": True,
    "x": 820,
    "y": 96,
    "width": 420,
    "height": 360,
}


def load_floating_lyrics_settings(
    path: Path = FLOATING_LYRICS_STATE_PATH,
) -> dict[str, object]:
    """Load the small user-owned floating lyric state/config document."""
    state = dict(FLOATING_LYRICS_DEFAULTS)
    if not path.exists():
        return state

    try:
        payload = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, json.JSONDecodeError) as error:
        raise DashboardError(f"Floating lyric тохиргоо уншиж чадсангүй: {error}") from error

    if not isinstance(payload, dict):
        raise DashboardError("Floating lyric тохиргоо JSON object байх ёстой.")
    state.update({key: payload[key] for key in state if key in payload})
    return state


def save_floating_lyrics_settings(
    updates: dict[str, object],
    path: Path = FLOATING_LYRICS_STATE_PATH,
) -> dict[str, object]:
    """Merge and atomically save settings without losing the live window position."""
    state = load_floating_lyrics_settings(path)
    state.update({key: value for key, value in updates.items() if key in state})

    temporary_path = path.with_name(f".{path.name}.{os.getpid()}.tmp")
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        temporary_path.write_text(
            json.dumps(state, ensure_ascii=False, indent=2) + "\n",
            encoding="utf-8",
        )
        temporary_path.replace(path)
    except OSError as error:
        with contextlib.suppress(OSError):
            temporary_path.unlink()
        raise DashboardError(f"Floating lyric тохиргоо хадгалж чадсангүй: {error}") from error
    return state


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

    def show_help(
        self,
        title: str,
        bindings: list[tuple[str, str]],
        *,
        pose: str = "question",
    ) -> None:
        while True:
            _height, width = self.terminal.size()
            self.terminal.draw(
                branded_page(help_lines(bindings, width)),
                pet_path=PET_POSES[pose],
                footer_lines=1,
            )
            event, value = self.terminal.read_event()
            if event in {"left", "enter"} or (event == "text" and value == "?"):
                return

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
                    _height, width = self.terminal.size()
                    lines = branded_page(
                        page_header(
                            title,
                            path=("Нүүр", title),
                            helper="Сонгосон хэрэгсэл нээгдэж байна.",
                            width=width,
                        )
                        + [status_line("working", "Ажиллуулж байна")]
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
        _height, width = self.terminal.size()
        self.terminal.draw(
            branded_page(
                [
                    *page_header(
                        "SYSTEM-DOCTOR",
                        path=("Нүүр", "System Doctor"),
                        helper="Live system-ийн төлөвийг уншиж байна.",
                        width=width,
                    ),
                    status_line("working", "Шалгалтууд ажиллаж байна…"),
                    "",
                    f"  {DIM}Үр дүн бэлэн болмогц автоматаар нээгдэнэ.{RESET}",
                ]
            ),
            pet_path=PET_POSES["question"],
        )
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
            height, width = self.terminal.size()
            header = page_header(
                title,
                path=("Нүүр", title),
                helper="↑/↓ товчоор үр дүнг гүйлгэж харна.",
                width=width,
            )
            body_height = max(1, height - len(render_brand()) - len(header) - 4)
            max_offset = max(0, len(output) - body_height)
            offset = min(offset, max_offset)
            visible = output[offset : offset + body_height]
            position = f"{offset + 1}-{offset + len(visible)}/{len(output)}"
            lines = branded_page(
                [
                    *header,
                    *visible,
                    "",
                    nav_footer(action="Буцах", extra=(position,)),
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
            elif event == "text" and _value == "?":
                self.show_help(
                    title,
                    [
                        ("↑ / ↓", "Үр дүнг дээш, доош гүйлгэнэ"),
                        ("Enter / ←", "Өмнөх дэлгэц рүү буцна"),
                        ("Esc", "YESKO-оос гарна"),
                    ],
                    pose=pet_pose,
                )

    def main_menu(self) -> None:
        selected = 0

        tool_options = [
            TableItem(
                entry.shortcut,
                entry.title,
                entry.command,
                entry.description,
                entry.emoji,
            )
            for entry in ROOT_MENU
            if entry.section == "tool"
        ]
        portal_options = [
            TableItem(
                entry.shortcut,
                entry.title,
                entry.command,
                entry.description,
                entry.emoji,
            )
            for entry in ROOT_MENU
            if entry.section == "portal"
        ]
        options = [*tool_options, *portal_options]
        option_numbers = {item.number: index for index, item in enumerate(options)}
        option_numbers["w"] = option_numbers["W"]

        while True:
            height, width = self.terminal.size()
            selected_number = options[selected].number
            compact_root = height < 30 or width < 72
            lines = [
                *render_brand(),
                f"  {CYAN}{BOLD}TERMINAL-DASHBOARD{RESET}"
                f"  {DIM}{self.session_audio.status_text()}{RESET}",
                *table_section(
                    "OWN TOOLS",
                    tool_options,
                    selected_number,
                    width,
                    headers=not compact_root,
                    compact=compact_root,
                ),
                *table_section(
                    "PORTAL",
                    portal_options,
                    selected_number,
                    width,
                    headers=not compact_root,
                    compact=compact_root,
                ),
                *(
                    [f"  {DIM}{options[selected].description}{RESET}"]
                    if compact_root
                    else []
                ),
                nav_footer(
                    action="Нээх",
                    back=False,
                    extra=("D Эмч", "M Хөгжим"),
                    help=not compact_root,
                ),
            ]

            self.terminal.draw(
                lines,
                pet_path=PET_MENU_POSES[selected % len(PET_MENU_POSES)],
                footer_lines=1,
                above_divider_lines=1 if compact_root else 0,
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
            elif event == "text" and value.lower() == "m":
                self.session_audio.toggle_pause()
            elif event == "text" and value == "?":
                self.show_help(
                    "TERMINAL-DASHBOARD",
                    [
                        ("↑ / ↓", "Tool эсвэл portal сонгоно"),
                        ("1–8 / W / 0", "Дугаараар шууд нээнэ (W = Sync, 0 = AI)"),
                        ("Enter / →", "Сонгосныг нээнэ"),
                        ("D", "Системийн эмчийг нээнэ"),
                        ("M", "Хөгжмийг pause/resume хийнэ"),
                        ("Esc", "YESKO-оос гарна"),
                    ],
                )
            elif event in {"enter", "right"}:
                self.open_option(selected)

    def open_option(self, selected: int) -> None:
        try:
            route = ROOT_MENU[selected].route
        except IndexError as error:
            raise DashboardError(f"Unknown Dashboard option index: {selected}") from error

        routes = {
            "terminal_hotkeys": lambda: self.run_cooked(
                "HOTKEY-TO-TEXT",
                hotkey_command(),
                env=tool_env(),
                pet_pose="shy",
                branded=False,
            ),
            "touchpad_gestures": lambda: self.run_cooked(
                "TOUCHPAD-GESTURES",
                [str(TOUCHPAD_TOOL)],
                env=tool_env(),
                pet_pose="sitting",
                branded=False,
            ),
            "youtube_downloader": lambda: self.run_cooked(
                "YOUTUBE-DOWNLOADER",
                [str(YT_TOOL)],
                env=tool_env(),
                pet_pose="wave",
                branded=False,
            ),
            "battery_control": self.battery_menu,
            "zugeer_align": lambda: self.run_cooked(
                "ZUGEER-ALIGN",
                [str(ZUGEER_ALIGN_TOOL)],
                pet_pose="side",
            ),
            "dns_network_control": self.dns_menu,
            "caelestia": self.caelestia_menu,
            "sudo_session_control": self.sudo_session_menu,
            "syncthing": self.open_syncthing_web_gui,
            "ai": self.ai_menu,
        }
        try:
            handler = routes[route]
        except KeyError as error:
            raise DashboardError(f"Unknown Dashboard route: {route}") from error
        handler()

    def sudo_session_menu(self) -> None:
        selected = 0
        options = [
            MenuItem("STATUS", "Sudo cache болон YESKO timeout тохиргоог prompt-гүй харна"),
            MenuItem("5 МИНУТ", "Дараагийн sudo login-оос хойш cache 5 минут хүчинтэй"),
            MenuItem("15 МИНУТ", "Дараагийн sudo login-оос хойш cache 15 минут хүчинтэй"),
            MenuItem("30 МИНУТ", "Дараагийн sudo login-оос хойш cache 30 минут хүчинтэй"),
            MenuItem("ОДОО LOCK", "Одоогийн terminal-ийн sudo cache-г шууд цэвэрлэнэ"),
            MenuItem("SYSTEM DEFAULT", "YESKO timeout policy-г устгаж system default руу буцна"),
        ]
        actions: list[tuple[str, str | None]] = [
            ("status", None),
            ("set", "5"),
            ("set", "15"),
            ("set", "30"),
            ("lock", None),
            ("reset", None),
        ]

        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    "SUDO-SESSION-CONTROL",
                    path=("Нүүр", "Sudo Session"),
                    helper="Password хадгалахгүй; зөвхөн sudo cache-ийн хугацаа болон lock-г удирдана.",
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Ажиллуулах")]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES["question"],
                footer_lines=1,
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {"1", "2", "3", "4", "5", "6"}:
                selected = int(value) - 1
                self.run_sudo_session_action(*actions[selected])
            elif event in {"enter", "right"}:
                self.run_sudo_session_action(*actions[selected])
            elif event == "left":
                return
            elif event == "text" and value == "?":
                self.show_help(
                    "SUDO-SESSION-CONTROL",
                    [
                        ("↑ / ↓", "Action сонгоно"),
                        ("1–6", "Action-ийг дугаараар ажиллуулна"),
                        ("Enter / →", "Сонгосон action-ийг ажиллуулна"),
                        ("←", "Нүүр рүү буцна"),
                        ("Esc", "YESKO-оос гарна"),
                    ],
                )

    def run_sudo_session_action(self, action: str, value: str | None) -> None:
        if action == "status":
            self.run_output_viewer(
                "SUDO-SESSION-CONTROL · Status",
                [str(SUDO_SESSION_TOOL), "status"],
                pet_pose="question",
            )
            return

        commands = {
            ("set", "5"): [str(SUDO_SESSION_TOOL), "set", "5"],
            ("set", "15"): [str(SUDO_SESSION_TOOL), "set", "15"],
            ("set", "30"): [str(SUDO_SESSION_TOOL), "set", "30"],
            ("lock", None): [str(SUDO_SESSION_TOOL), "lock"],
            ("reset", None): [str(SUDO_SESSION_TOOL), "reset"],
        }
        command = commands[(action, value)]
        description = {
            ("set", "5"): "Sudo cache timeout-г 5 минут болгоно. Энэ нь зөвхөн таны user-д хамаарна.",
            ("set", "15"): "Sudo cache timeout-г 15 минут болгоно. Энэ нь зөвхөн таны user-д хамаарна.",
            ("set", "30"): "Sudo cache timeout-г 30 минут болгоно. Энэ нь зөвхөн таны user-д хамаарна.",
            ("lock", None): "Одоогийн terminal-ийн sudo cache-г даруй түгжинэ.",
            ("reset", None): "YESKO-ийн sudo timeout policy-г устгаж system default руу буцна.",
        }[(action, value)]
        if not self.confirm_action("SUDO-SESSION-CONTROL", description):
            return
        self.run_cooked(
            "SUDO-SESSION-CONTROL",
            command,
            pet_pose="question",
        )

    def confirm_action(
        self,
        title: str,
        message: str,
        *,
        pose: str = "question",
    ) -> bool:
        selected = 0
        options = [
            MenuItem(
                "ҮГҮЙ",
                "Юу ч өөрчлөхгүйгээр өмнөх дэлгэц рүү буцна",
            ),
            MenuItem(
                "ТИЙМ",
                "Сонгосон өөрчлөлтийг одоо ажиллуулна",
            ),
        ]

        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    title,
                    path=(
                        "Нүүр",
                        "Caelestia",
                        "Wallpaper Control",
                        "Баталгаажуулах",
                    ),
                    helper=message,
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Батлах")]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES[pose],
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value.lower() == "n":
                return False
            elif event == "text" and value.lower() == "y":
                return True
            elif event == "text" and value in {"1", "2"}:
                return value == "2"
            elif event in {"enter", "right"}:
                return selected == 1
            elif event == "left":
                return False

    def caelestia_menu(self) -> None:
        selected = 0
        options = [
            MenuItem(
                "WALLPAPER-CONTROL",
                (
                    "Wallpaper scroll patch, compatibility, "
                    "backup болон restore"
                ),
            ),
            MenuItem(
                "FLOATING-LYRICS",
                "Lyrics tear-off, exact 1:1 drag, байрлал болон visibility",
            ),
            MenuItem(
                "OTHER",
                "Хувийн жижиг тохиргоо болон tool-уудын checklist",
            ),
        ]

        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    "CAELESTIA",
                    path=("Нүүр", "Own Tools", "Caelestia"),
                    helper=(
                        "Caelestia-тай холбоотой хэрэгслүүд "
                        "энэ folder дотор байрлана."
                    ),
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Нээх")]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES["heart"],
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {"1", "2", "3"}:
                selected = int(value) - 1
                if selected == 0:
                    self.wallpaper_control_menu()
                elif selected == 1:
                    self.floating_lyrics_menu()
                else:
                    self.other_menu()
            elif event in {"enter", "right"}:
                if selected == 0:
                    self.wallpaper_control_menu()
                elif selected == 1:
                    self.floating_lyrics_menu()
                else:
                    self.other_menu()
            elif event == "left":
                return

    def floating_lyrics_menu(self) -> None:
        selected = 0

        while True:
            options = [
                MenuItem(
                    "RESET POSITION",
                    "Floating lyric-ийг eDP-1 дээрх 820 × 96 байрлалд буцаана",
                ),
                MenuItem(
                    "HIDE FLOATING LYRICS",
                    "Одоо салгасан lyric panel харагдаж байвал хаана",
                ),
                MenuItem("← BACK", "CAELESTIA folder руу буцна"),
            ]

            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    "FLOATING-LYRICS",
                    path=("Нүүр", "Own Tools", "Caelestia", "Floating Lyrics"),
                    helper=(
                        "Lyrics гарчгийг чирээд суллахад dashboard хаагдаж, "
                        "lyric тэр байрлалд үлдэнэ. Drag нь тогтмол 1:1."
                    ),
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Сонгох")]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES["heart"],
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {"1", "2", "3"}:
                selected = int(value) - 1
                if selected == 2:
                    return
                if selected == 0:
                    save_floating_lyrics_settings(
                        {"screen": "eDP-1", "x": 820, "y": 96}
                    )
                else:
                    save_floating_lyrics_settings({"visible": False})
            elif event in {"enter", "right"}:
                if selected == 2:
                    return
                if selected == 0:
                    save_floating_lyrics_settings(
                        {"screen": "eDP-1", "x": 820, "y": 96}
                    )
                else:
                    save_floating_lyrics_settings({"visible": False})
            elif event == "left":
                return

    def wallpaper_control_menu(self) -> None:
        selected = 0
        options = [
            MenuItem(
                "STATUS",
                "Patch, command shim болон runtime төлөвийг шалгана",
            ),
            MenuItem(
                "CHECK COMPATIBILITY",
                "Stock Caelestia patch-тэй нийцэх эсэхийг шалгана",
            ),
            MenuItem(
                "APPLY PATCH",
                "Backup үүсгээд local Caelestia-д patch хэрэглэнэ",
            ),
            MenuItem(
                "SHOW BACKUPS",
                "Archive дахь wallpaper backup-уудыг харна",
            ),
            MenuItem(
                "RESTORE LATEST BACKUP",
                "Хамгийн сүүлийн local Caelestia backup-ийг сэргээнэ",
            ),
            MenuItem(
                "SELF-TEST",
                "Command болон dependency-г шалгана",
            ),
            MenuItem(
                "← BACK",
                "CAELESTIA folder руу буцна",
            ),
        ]
        actions = (
            "status",
            "check",
            "apply",
            "backups",
            "restore",
            "self-test",
            "back",
        )

        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    "WALLPAPER-CONTROL",
                    path=("Нүүр", "Caelestia", "Wallpaper Control"),
                    helper=(
                        "Apply болон Restore нь "
                        "баталгаажуулсны дараа л ажиллана."
                    ),
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Ажиллуулах")]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES["side"],
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {
                "1", "2", "3", "4", "5", "6", "7"
            }:
                selected = int(value) - 1
                action = actions[selected]
                if action == "back":
                    return
                self.run_wallpaper_action(action)
            elif event in {"enter", "right"}:
                action = actions[selected]
                if action == "back":
                    return
                self.run_wallpaper_action(action)
            elif event == "left":
                return

    def run_wallpaper_action(self, action: str) -> None:
        labels = {
            "status": "WALLPAPER-CONTROL · Status",
            "check": "WALLPAPER-CONTROL · Compatibility",
            "apply": "WALLPAPER-CONTROL · Apply Patch",
            "backups": "WALLPAPER-CONTROL · Backups",
            "restore": "WALLPAPER-CONTROL · Restore Latest",
            "self-test": "WALLPAPER-CONTROL · Self-test",
        }
        flags = {
            "status": "--status",
            "check": "--check",
            "apply": "--apply",
            "backups": "--show-backups",
            "restore": "--restore",
            "self-test": "--self-test",
        }

        if action in {"status", "check", "backups", "self-test"}:
            self.run_output_viewer(
                labels[action],
                [str(WALLPAPER_TOOL), flags[action]],
                pet_pose="side",
            )
            return

        confirmations = {
            "apply": (
                "APPLY PATCH?",
                (
                    "Одоогийн local Caelestia backup хийгдээд "
                    "patch дахин хэрэглэгдэнэ."
                ),
            ),
            "restore": (
                "RESTORE LATEST BACKUP?",
                (
                    "Одоогийн local Caelestia хамгийн сүүлийн "
                    "backup-аар солигдоно."
                ),
            ),
        }
        title, message = confirmations[action]

        if not self.confirm_action(
            title,
            message,
            pose="question",
        ):
            return

        self.run_cooked(
            labels[action],
            [str(WALLPAPER_TOOL), flags[action]],
            pet_pose="side",
        )

    def open_syncthing_web_gui(self) -> None:
        try:
            subprocess.Popen(
                ["xdg-open", SYNCTHING_WEB_GUI],
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL,
                start_new_session=True,
            )
        except OSError as error:
            raise DashboardError(f"Syncthing Web GUI нээж чадсангүй: {error}") from error

    def battery_menu(self) -> None:
        selected = 0

        options = [
            MenuItem("Одоогийн төлөв", "Одоогийн charge threshold-ийг харна"),
            MenuItem("100% хүртэл цэнэглэх", "Start 95% · Stop 100%"),
            MenuItem("80% хамгаалалт", "Start 75% · Stop 80%"),
            MenuItem("100% → 80% auto", "100%-д хүрэхэд notification өгч 80% хамгаалалт руу шилжинэ"),
        ]

        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    "BATTERY-CONTROL",
                    path=("Нүүр", "Battery"),
                    helper="100% болон 80% нь manual горим. Auto сонголт л 100%-ийн дараа 80% руу шилжинэ.",
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Ажиллуулах")]
            )

            self.terminal.draw(
                lines,
                pet_path=PET_POSES["wave"],
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {"1", "2", "3", "4"}:
                selected = int(value) - 1
                self.run_battery_action(selected)
            elif event in {"enter", "right"}:
                self.run_battery_action(selected)
            elif event == "left":
                return
            elif event == "text" and value == "?":
                self.show_help(
                    "BATTERY-CONTROL",
                    [
                        ("↑ / ↓", "Горим сонгоно"),
                        ("1–4", "Дугаараар шууд ажиллуулна"),
                        ("Enter / →", "Сонгосон горимыг ажиллуулна"),
                        ("←", "Нүүр рүү буцна"),
                    ],
                    pose="wave",
                )

    def prompt_other_label(self) -> str:
        """Ask for one private checklist label outside raw-terminal mode."""
        with self.terminal.cooked():
            print("\x1b[2J\x1b[HOTHER · Шинэ мөр")
            print("Жижиг хувийн тохиргоо эсвэл tool-ийн нэр бичнэ.")
            try:
                return input("Нэр: ").strip()
            except EOFError:
                return ""

    def other_menu(self) -> None:
        items = load_other_checklist()
        selected = 0

        while True:
            _height, width = self.terminal.size()
            if items:
                rows: list[str] = []
                for index, item in enumerate(items):
                    active = index == selected
                    style = f"{CYAN}{BOLD}" if active else DIM
                    cursor = symbol("cursor") if active else " "
                    check = symbol("check_on" if item.checked else "check_off")
                    rows.append(
                        f"  {style}{cursor} {index + 1}. {check} "
                        f"{truncate_ansi(item.label, max(12, width - 14))}{RESET}"
                    )
                checked = sum(item.checked for item in items)
                detail = f"{checked}/{len(items)} тэмдэглэгдсэн. Space дарж ON/OFF солино."
            else:
                rows = [f"  {DIM}Жагсаалт хоосон. A дарж жижиг тохиргоо эсвэл tool нэмнэ.{RESET}"]
                detail = "Хувийн жижиг зүйлсийг энд л хадгална."

            footer = (
                f"  {DIM}{symbol('updown')} Сонгох   Space ON/OFF   A Нэмэх   "
                f"Delete Устгах   {symbol('back')} Буцах   Esc Гарах{RESET}"
            )
            lines = branded_page(
                page_header(
                    "OTHER",
                    path=("Нүүр", "Other"),
                    helper="Том project биш, хувийн жижиг тохиргоо болон tool-уудын checklist.",
                    width=width,
                )
                + rows
                + ["", f"  {DIM}{truncate_ansi(detail, max(12, width - 4))}{RESET}", footer]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES["question"],
                footer_lines=1,
                above_divider_lines=1,
            )
            event, value = self.terminal.read_event()

            if event == "up" and items:
                selected = (selected - 1) % len(items)
            elif event == "down" and items:
                selected = (selected + 1) % len(items)
            elif event == "text" and value == " " and items:
                items[selected].checked = not items[selected].checked
                save_other_checklist(items)
            elif event == "text" and value.lower() == "a":
                label = self.prompt_other_label()
                if label:
                    items.append(OtherChecklistItem(label))
                    selected = len(items) - 1
                    save_other_checklist(items)
            elif event == "delete" and items:
                del items[selected]
                selected = min(selected, len(items) - 1)
                save_other_checklist(items)
            elif event == "left":
                return
            elif event == "text" and value == "?":
                self.show_help(
                    "OTHER",
                    [
                        ("↑ / ↓", "Checklist мөр сонгоно"),
                        ("Space", "Сонгосон мөрийг ON/OFF солино"),
                        ("A", "Шинэ жижиг тохиргоо эсвэл tool нэмнэ"),
                        ("Delete", "Сонгосон мөрийг устгана"),
                        ("←", "Нүүр рүү буцна"),
                    ],
                    pose="question",
                )

    def dns_menu(self) -> None:
        selected = 0
        options = [
            MenuItem("Одоогийн DNS төлөв", "systemd-resolved болон DoT policy-г харна"),
            MenuItem("DoT policy асаах", "NextDNS + Quad9 policy-г sudo-оор идэвхжүүлнэ"),
            MenuItem("DoT policy унтраах", "Managed drop-in-ийг sudo-оор салгана"),
            MenuItem("Quad9 readiness шалгах", "Хоёр DoT endpoint-ийн TLS-ийг read-only шалгана"),
            MenuItem("Rollback", "Сүүлийн dnsctl on/off-ийн өмнөх төлөв рүү буцна"),
        ]
        actions = ("status", "on", "off", "check", "rollback")

        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = branded_page(
                page_header(
                    "DNS-NETWORK-CONTROL",
                    path=("Нүүр", "DNS / Network"),
                    helper="NextDNS DoT + Quad9 secondary readiness. Strict sequential fallback биш.",
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Ажиллуулах")]
            )
            self.terminal.draw(
                lines,
                pet_path=PET_POSES["cry"],
                above_divider_lines=len(detail_lines),
            )
            event, value = self.terminal.read_event()

            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value in {"1", "2", "3", "4", "5"}:
                selected = int(value) - 1
                self.run_dns_action(actions[selected])
            elif event in {"enter", "right"}:
                self.run_dns_action(actions[selected])
            elif event == "left":
                return
            elif event == "text" and value == "?":
                self.show_help(
                    "DNS-NETWORK-CONTROL",
                    [
                        ("↑ / ↓", "DNS action сонгоно"),
                        ("1–5", "Action-ийг дугаараар ажиллуулна"),
                        ("Enter / →", "Сонгосон action-ийг ажиллуулна"),
                        ("←", "Нүүр рүү буцна"),
                    ],
                    pose="cry",
                )

    def run_dns_action(self, action: str) -> None:
        labels = {
            "status": "DNS-NETWORK-CONTROL · Status",
            "on": "DNS-NETWORK-CONTROL · Enable",
            "off": "DNS-NETWORK-CONTROL · Disable",
            "check": "DNS-NETWORK-CONTROL · Readiness",
            "rollback": "DNS-NETWORK-CONTROL · Rollback",
        }
        if action in {"status", "check"}:
            self.run_output_viewer(labels[action], [str(DNS_TOOL), action], pet_pose="cry")
            return
        self.run_cooked(labels[action], [str(DNS_TOOL), action], pet_pose="cry")

    def ai_menu(self) -> None:
        selected = 0
        options = [
            TableItem(number, label, command, description)
            for number, label, command, description in AI_PORTAL_OPTIONS
        ]

        while True:
            _height, width = self.terminal.size()
            lines = branded_page(
                page_header(
                    "AI PORTAL",
                    path=("Нүүр", "Portal", "AI"),
                    helper="Сонгосон CLI өөрийн native дэлгэцээр нээгдэнэ.",
                    width=width,
                )
                + table_section("AI CLI", options, options[selected].number, width)
                + ["", nav_footer(action="Нээх")]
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
            elif event == "text" and value == "?":
                self.show_help(
                    "AI PORTAL",
                    [
                        ("↑ / ↓", "AI CLI profile сонгоно"),
                        ("1–4", "Дугаараар шууд нээнэ"),
                        ("Enter / →", "Сонгосон CLI-г нээнэ"),
                        ("←", "Нүүр рүү буцна"),
                    ],
                    pose=AI_PORTAL_POSES[selected],
                )

    def run_battery_action(self, selected: int) -> None:
        action = ("status", "on", "off", "auto")[selected]
        labels = (
            "Battery status",
            "Charge to 100%",
            "Return to safe 80%",
            "Auto switch 100% to 80%",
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
  thk    HOTKEY-TO-TEXT
  tpg    TOUCHPAD-GESTURES
  ytd    YOUTUBE-DOWNLOADER
  bat    BATTERY-CONTROL
  zugeer-align  ZUGEER-ALIGN
  dnsctl DNS-NETWORK-CONTROL
  caelestia-reapply-wallpaper-loop  WALLPAPER-CONTROL
  doc    SYSTEM-DOCTOR

Portal routes (no wrapper commands are created):
  Syncthing Web GUI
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
    assert len(PET_MENU_POSES) == 10
    assert all(path.is_file() for path in PET_POSES.values())
    assert kitty_pet_command(PET_POSES["idle"])[-1] == str(PET_POSES["idle"])
    assert PET_PLACE == "18x8@47x1"
    truncated = truncate_ansi(f"{CYAN}{BOLD}selected line{RESET}", 8)
    assert truncated.startswith(f"{CYAN}{BOLD}")
    assert truncated.endswith(RESET)
    assert visible_width(truncated) == 8
    assert YT_TOOL.name == "ytd"
    assert BATTERY_TOOL.name == "bat"
    assert DOCTOR_TOOL.name == "doc"
    assert ZUGEER_ALIGN_TOOL.name == "zugeer-align"
    assert DNS_TOOL.name == "dnsctl"
    assert WALLPAPER_TOOL.name == "caelestia-reapply-wallpaper-loop"
    assert SUDO_SESSION_TOOL.name == "sudo-session"
    assert OTHER_CHECKLIST_PATH.name == "other-checklist.json"
    assert SYNCTHING_WEB_GUI == "http://127.0.0.1:8384"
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
