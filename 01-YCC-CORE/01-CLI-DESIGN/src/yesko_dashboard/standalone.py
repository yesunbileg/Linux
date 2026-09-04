#!/usr/bin/env python3
"""Branded result viewer for direct one-shot Dashboard commands."""

from __future__ import annotations

import os
import re
import select
import shutil
import subprocess
import sys
import termios
import tty
from pathlib import Path

try:
    from .branding import KittyPet, PET_POSES, branded_page
    from .ui import RED, help_lines, nav_footer, page_header
except ImportError:
    from branding import KittyPet, PET_POSES, branded_page  # type: ignore[no-redef]
    from ui import (  # type: ignore[no-redef]
        RED,
        help_lines,
        nav_footer,
        page_header,
    )


CSI = "\x1b["
RESET = f"{CSI}0m"
DIM = f"{CSI}2m"
ANSI_RE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")


try:
    from .ui import visible_width
except ImportError:
    from ui import visible_width  # type: ignore[no-redef]


def truncate(text: str, width: int) -> str:
    if width <= 0:
        return ""
    if visible_width(text) <= width:
        return text

    plain_width = max(0, width - 3)
    pieces: list[str] = []
    position = 0
    used = 0
    while position < len(text) and used < plain_width:
        escape = ANSI_RE.match(text, position)
        if escape is not None:
            pieces.append(escape.group())
            position = escape.end()
            continue
        pieces.append(text[position])
        used += 1
        position += 1
    return "".join(pieces) + "." * min(3, width) + RESET


def terminal_size() -> tuple[int, int]:
    size = shutil.get_terminal_size((90, 28))
    return size.lines, size.columns


def write(text: str) -> None:
    sys.stdout.write(text)
    sys.stdout.flush()


def with_footer_divider(lines: list[str], height: int, width: int) -> list[str]:
    """Keep the result-viewer controls visible below a full-width divider."""
    footer = lines[-1:]
    body = lines[:-1][: max(0, height - len(footer) - 1)]
    return [
        *body,
        *("" for _ in range(max(0, height - len(body) - len(footer) - 1))),
        f"{DIM}{'─' * max(1, width)}{RESET}",
        *footer,
    ]


def read_event(fd: int) -> str:
    first = os.read(fd, 1)
    if first in {b"\r", b"\n"}:
        return "enter"
    if first == b"\x03":
        return "escape"
    if first == b"?":
        return "help"
    if first != b"\x1b":
        return "other"

    ready, _, _ = select.select([fd], [], [], 0.05)
    if not ready:
        return "escape"
    sequence = first + os.read(fd, 8)
    if sequence.startswith((b"\x1b[A", b"\x1bOA")):
        return "up"
    if sequence.startswith((b"\x1b[B", b"\x1bOB")):
        return "down"
    if sequence.startswith((b"\x1b[D", b"\x1bOD")):
        return "left"
    if sequence.startswith((b"\x1b[C", b"\x1bOC")):
        return "right"
    return "escape"


def run_command(command: list[str]) -> tuple[int, list[str]]:
    environment = os.environ.copy()
    environment["YESKO_STANDALONE_CHILD"] = "1"
    try:
        result = subprocess.run(
            command,
            check=False,
            env=environment,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
    except OSError as error:
        return 127, [f"{RED}Could not run {command[0]}: {error}{RESET}"]
    return result.returncode, result.stdout.splitlines()


def show_result(title: str, pose: str, output: list[str], exit_code: int) -> int:
    if exit_code and exit_code != 130:
        output.extend(["", f"{RED}Command exited with code {exit_code}.{RESET}"])
    if not output:
        output = [f"{DIM}No output.{RESET}"]

    fd = sys.stdin.fileno()
    original = termios.tcgetattr(fd)
    pet = KittyPet()
    offset = 0
    result = 0
    write("\x1b[?1049h\x1b[?25l")

    try:
        tty.setraw(fd)
        while True:
            height, width = terminal_size()
            header = page_header(
                title,
                path=("Нүүр", title),
                helper="↑/↓ товчоор гаралтыг гүйлгэж харна.",
                width=width,
            )
            body_height = max(1, height - len(header) - 13)
            max_offset = max(0, len(output) - body_height)
            offset = min(offset, max_offset)
            body = output[offset : offset + body_height]
            position = f"{offset + 1}-{offset + len(body)}/{len(output)}"
            lines = branded_page(
                [
                    *header,
                    *body,
                    "",
                    nav_footer(action="Буцах", extra=(position,)),
                ]
            )
            rendered = [
                truncate(line, max(1, width - 1))
                for line in with_footer_divider(lines, height, width)
            ]
            pet.clear()
            write("\x1b[2J\x1b[H" + "\r\n".join(rendered) + RESET)
            pet.show(pose, height, width)

            event = read_event(fd)
            if event == "up":
                offset = max(0, offset - 1)
            elif event == "down":
                offset = min(max_offset, offset + 1)
            elif event in {"left", "right", "enter"}:
                break
            elif event == "help":
                while True:
                    help_rendered = [
                        truncate(line, max(1, width - 1))
                        for line in with_footer_divider(
                            branded_page(
                                help_lines(
                                    [
                                        ("↑ / ↓", "Гаралтыг дээш, доош гүйлгэнэ"),
                                        ("Enter / ←", "Өмнөх дэлгэц рүү буцна"),
                                        ("Esc", "YESKO-оос гарна"),
                                    ],
                                    width,
                                )
                            ),
                            height,
                            width,
                        )
                    ]
                    pet.clear()
                    write("\x1b[2J\x1b[H" + "\r\n".join(help_rendered) + RESET)
                    pet.show(pose, height, width)
                    close_event = read_event(fd)
                    if close_event == "escape":
                        return 130
                    if close_event in {"help", "left", "right", "enter"}:
                        break
            elif event == "escape":
                result = 130
                break
    finally:
        pet.clear()
        write(f"{RESET}\x1b[?25h\x1b[?1049l")
        termios.tcsetattr(fd, termios.TCSADRAIN, original)

    return result


def main() -> int:
    arguments = sys.argv[1:]
    if len(arguments) < 4 or arguments[2] != "--":
        print("usage: standalone.py TITLE POSE -- COMMAND [ARGS...]", file=sys.stderr)
        return 2

    title, pose = arguments[:2]
    if pose not in PET_POSES:
        print(f"unknown pet pose: {pose}", file=sys.stderr)
        return 2
    command = arguments[3:]

    if not (sys.stdin.isatty() and sys.stdout.isatty()):
        os.execvpe(command[0], command, os.environ.copy())

    code, output = run_command(command)
    viewer_code = show_result(title, pose, output, code)
    return viewer_code or code


if __name__ == "__main__":
    raise SystemExit(main())
