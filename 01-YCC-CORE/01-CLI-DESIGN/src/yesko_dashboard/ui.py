"""Small, dependency-free presentation helpers shared by YESKO terminal tools."""

from __future__ import annotations

import os
import re
from dataclasses import dataclass
from typing import Iterable, Sequence


CSI = "\x1b["
RESET = f"{CSI}0m"
BOLD = f"{CSI}1m"
DIM = f"{CSI}2m"
CYAN = f"{CSI}36m"
BLUE = f"{CSI}34m"
GREEN = f"{CSI}32m"
YELLOW = f"{CSI}33m"
RED = f"{CSI}31m"
MAGENTA = f"{CSI}35m"
SELECT_BG = f"{CSI}48;2;82;145;220m"
COMPOSER_BG = f"{CSI}48;2;36;36;36m"
BLACK = f"{CSI}30m"
WHITE = f"{CSI}37m"
ANSI_RE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")


def ascii_mode() -> bool:
    return os.environ.get("YESKO_ASCII") == "1"


def symbol(name: str) -> str:
    """Return a stable terminal glyph, with an ASCII escape hatch."""
    ascii_symbols = {
        "keyboard": "[K]",
        "touchpad": "[T]",
        "battery": "[B]",
        "tree": "[C]",
        "sync": "[S]",
        "ai": "[AI]",
        "doctor": "[+]",
        "music": "[M]",
        "info": "[i]",
        "ok": "[+]",
        "warning": "[!]",
        "error": "[x]",
        "check_on": "[x]",
        "check_off": "[ ]",
        "cursor": ">",
        "back": "<-",
        "updown": "up/dn",
    }
    glyphs = {
        "keyboard": "⌨",
        "touchpad": "▱",
        "battery": "▰",
        "tree": "⌘",
        "sync": "↻",
        "ai": "◈",
        "doctor": "✚",
        "music": "♪",
        "info": "i",
        "ok": "✓",
        "warning": "!",
        "error": "×",
        "check_on": "☑",
        "check_off": "☐",
        "cursor": "›",
        "back": "←",
        "updown": "↑/↓",
    }
    return ascii_symbols.get(name, "[?]") if ascii_mode() else glyphs.get(name, "?")


def visible_width(text: str) -> int:
    return len(ANSI_RE.sub("", text))


def truncate(text: str, width: int) -> str:
    if width <= 0:
        return ""
    plain = ANSI_RE.sub("", text)
    if len(plain) <= width:
        return text
    if width < 4:
        return "." * width
    return plain[: width - 3] + "..."


def responsive_mode(width: int) -> str:
    if width < 58:
        return "narrow"
    if width < 94:
        return "medium"
    return "wide"


def breadcrumb(parts: Sequence[str], width: int) -> str:
    if not parts:
        return ""
    separator = " / " if ascii_mode() else " › "
    return truncate(separator.join(part for part in parts if part), max(12, width))


def page_header(
    title: str,
    *,
    path: Sequence[str] = (),
    helper: str = "",
    right: str = "",
    width: int = 90,
) -> list[str]:
    usable = max(24, width - 4)
    rendered_title = truncate(title, usable)
    line = f"  {CYAN}{BOLD}{rendered_title}{RESET}"
    if right and responsive_mode(width) != "narrow":
        gap = max(2, usable - visible_width(rendered_title) - visible_width(right))
        line += " " * gap + f"{DIM}{right}{RESET}"

    lines = [line]
    if path:
        lines.append(f"  {DIM}{breadcrumb(path, usable)}{RESET}")
    if helper:
        lines.extend(["", f"  {DIM}{symbol('info')} {truncate(helper, usable - 3)}{RESET}"])
    lines.append("")
    return lines


@dataclass(frozen=True)
class MenuItem:
    label: str
    description: str = ""
    secondary: str = ""


@dataclass(frozen=True)
class TableItem:
    number: str
    label: str
    command: str
    description: str
    emoji: str = ""


def menu_lines(items: Sequence[MenuItem], selected: int, width: int) -> list[str]:
    """Render only the selectable menu rows.

    The selected item's explanation is deliberately rendered separately near the
    footer. Keeping it out of the row prevents a split-screen layout from
    squeezing the label and its description into each other.
    """
    lines: list[str] = []

    for index, item in enumerate(items):
        active = index == selected
        cursor = symbol("cursor") if active else " "
        prefix = f"{cursor} {index + 1}. {item.label}"
        lines.append(_menu_row(f"  {prefix}", width, active))
    return lines


def menu_detail_lines(items: Sequence[MenuItem], selected: int, width: int) -> list[str]:
    """Return the selected menu explanation as a footer-adjacent block."""
    if not items or not 0 <= selected < len(items):
        return []

    item = items[selected]
    detail = item.description
    if item.secondary:
        detail = f"{detail} · {item.secondary}" if detail else item.secondary
    if not detail:
        return []
    return [f"  {DIM}{truncate(detail, max(12, width - 4))}{RESET}"]


def table_section(
    title: str,
    items: Sequence[TableItem],
    selected_number: str,
    width: int,
    *,
    headers: bool = True,
    compact: bool = False,
) -> list[str]:
    """Render a command table without coupling it to a specific tool."""
    lines = [f"  {CYAN}{BOLD}{title}{RESET}", ""]
    mode = "narrow" if compact else responsive_mode(width)
    if headers and mode != "narrow":
        lines.extend(
            [
                f"  {DIM}     {'Tool':<28} {'CLI':<9} Description{RESET}",
                f"  {DIM}     {'─' * 28} {'─' * 9} {'─' * max(12, width - 51)}{RESET}",
            ]
        )

    for item in items:
        selected = item.number == selected_number
        cursor = symbol("cursor") if selected else " "
        label_text = f"{item.emoji} {item.label}" if item.emoji else item.label
        if mode == "narrow":
            text = f"  {cursor} {item.number}. {truncate(label_text, width - 8)}"
            lines.append(_menu_row(text, width, selected))
            continue

        label = truncate(label_text, 28)
        description_width = max(12, width - 51)
        text = (
            f"  {cursor} {item.number}. {label:<28} {item.command:<9} "
            f"{truncate(item.description, description_width)}"
        )
        lines.append(_menu_row(text, width, selected))
    return lines


def _menu_row(text: str, width: int, selected: bool) -> str:
    rendered = truncate(text, max(0, width))
    padding = " " * max(0, width - visible_width(rendered))
    if selected:
        return f"{SELECT_BG}{BLACK}{BOLD}{rendered}{padding}{RESET}"
    return f"{DIM}{rendered}{RESET}"


def selection_composer(text: str, width: int) -> str:
    """Render the current root-menu choice in SecCLI's charcoal input strip."""
    rendered = truncate(f"  {symbol('cursor')} {text}", max(0, width))
    padding = " " * max(0, width - visible_width(rendered))
    return f"{COMPOSER_BG}{WHITE}{rendered}{padding}{RESET}"


def status_line(kind: str, text: str) -> str:
    color = {
        "ok": GREEN,
        "working": CYAN,
        "warning": YELLOW,
        "error": RED,
        "info": BLUE,
    }.get(kind, CYAN)
    return f"  {color}{BOLD}{symbol(kind)} {text}{RESET}"


def nav_footer(
    *,
    action: str = "Нээх",
    back: bool = True,
    extra: Iterable[str] = (),
    help: bool = True,
) -> str:
    parts = [f"{symbol('updown')} Сонгох", f"Enter/→ {action}"]
    if back:
        parts.append(f"{symbol('back')} Буцах")
    parts.append("Esc Гарах")
    if help:
        parts.append("? Тусламж")
    parts.extend(extra)
    return f"  {DIM}{'   '.join(parts)}{RESET}"


def help_lines(bindings: Sequence[tuple[str, str]], width: int) -> list[str]:
    key_width = min(18, max((len(key) for key, _ in bindings), default=5) + 2)
    lines = [*page_header("ТУСЛАМЖ", path=("Тусламж",), width=width)]
    for key, meaning in bindings:
        lines.append(f"  {BOLD}{key:<{key_width}}{RESET} {truncate(meaning, width - key_width - 5)}")
    lines.extend(["", f"  {DIM}? / Esc - Хаах{RESET}"])
    return lines
