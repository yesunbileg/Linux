#!/usr/bin/env python3
"""Interactive manager for Alt and Alt+Caps text hotkeys."""

from __future__ import annotations

import argparse
import dataclasses
import json
import os
import re
import select
import shutil
import signal
import subprocess
import sys
import tempfile
import termios
import tty
import unicodedata
from pathlib import Path


ID_RE = re.compile(r"^(?P<mode>alt|alt-caps)-(?P<token>[a-z0-9])$")
FILE_RE = re.compile(r"^(?P<mode>alt|alt-caps)-(?P<token>[a-z0-9])\.txt$")
CSI = "\x1b["
RESET = f"{CSI}0m"
BOLD = f"{CSI}1m"
DIM = f"{CSI}2m"
CYAN = f"{CSI}36m"
INVERSE = f"{CSI}7m"
ANSI_RE = re.compile(r"\x1b\[[0-?]*[ -/]*[@-~]")
PROJECT_ROOT = Path(__file__).resolve().parents[2]
HYPRLAND_SESSION_HELPER = (
    PROJECT_ROOT.parent / "01-YCC-CORE" / "04-YESKO-RUNTIME"
    / "lib" / "hyprland-session.sh"
)
DASHBOARD_SOURCE = PROJECT_ROOT.parent / "01-YCC-CORE" / "01-CLI-DESIGN" / "src"
if str(DASHBOARD_SOURCE) not in sys.path:
    sys.path.insert(0, str(DASHBOARD_SOURCE))

from yesko_dashboard.ui import (
    MenuItem,
    help_lines,
    menu_detail_lines,
    menu_lines,
    nav_footer,
    page_header,
)


def dashboard_brand_page(lines: list[str]) -> list[str]:
    from yesko_dashboard.branding import branded_page

    return branded_page(lines)


def dashboard_pet():
    from yesko_dashboard.branding import KittyPet

    return KittyPet()

class HotkeyError(RuntimeError):
    pass


class ExitRequested(RuntimeError):
    pass


class BackRequested(RuntimeError):
    pass


@dataclasses.dataclass(frozen=True)
class Entry:
    hotkey_id: str
    key: str
    path: Path
    text: str


def normalize_key(raw: str) -> str:
    key = re.sub(r"\s+", "", raw).upper()
    for prefix in ("ALT+CAPS+", "CAPS+ALT+", "ALT+"):
        if key.startswith(prefix):
            token = key[len(prefix):]
            if re.fullmatch(r"[A-Z]", token):
                return ("ALT+" if prefix == "ALT+" else "ALT+CAPS+") + token
            raise HotkeyError("Text shortcuts support A-Z. Numbers belong to history/combos.")
    if re.fullmatch(r"[A-Z]", key):
        return "ALT+" + key
    raise HotkeyError("Use Alt+A or Alt+Caps+A.")


def key_to_id(key: str) -> str:
    normalized = normalize_key(key)
    return ("alt-caps-" if normalized.startswith("ALT+CAPS+") else "alt-") + normalized.rsplit("+", 1)[1].lower()


def id_to_key(hotkey_id: str) -> str:
    match = ID_RE.fullmatch(hotkey_id)
    if not match or not match.group("token").isalpha():
        raise HotkeyError(f"Invalid text hotkey id: {hotkey_id}")
    return ("ALT+CAPS+" if match.group("mode") == "alt-caps" else "ALT+") + match.group("token").upper()


def shortcut_label(key: str) -> str:
    return key.replace("ALT", "Alt").replace("CAPS", "Caps") if "+" in key else "Alt+" + key


def sort_key(entry: Entry) -> tuple[int, int | str]:
    key = entry.key
    if key.isdigit():
        return (0, int(key))
    if re.fullmatch(r"F\d+", key):
        return (2, int(key[1:]))
    return (1, key)


def one_line_preview(text: str) -> str:
    return re.sub(r"\s+", " ", text).strip()


def text_width(text: str) -> int:
    width = 0
    for char in ANSI_RE.sub("", text):
        if unicodedata.combining(char):
            continue
        width += 2 if unicodedata.east_asian_width(char) in {"W", "F"} else 1
    return width


def truncate(text: str, width: int) -> str:
    if width <= 0:
        return ""
    if text_width(text) <= width:
        return text
    if width <= 3:
        return "." * width
    styled = ANSI_RE.search(text) is not None
    result: list[str] = []
    used = 0
    index = 0
    while index < len(text):
        ansi = ANSI_RE.match(text, index)
        if ansi:
            result.append(ansi.group(0))
            index = ansi.end()
            continue
        char = text[index]
        char_width = 0 if unicodedata.combining(char) else (
            2 if unicodedata.east_asian_width(char) in {"W", "F"} else 1
        )
        if used + char_width > width - 3:
            break
        result.append(char)
        used += char_width
        index += 1
    return "".join(result) + "..." + (RESET if styled else "")


def atomic_write(path: Path, data: bytes, mode: int = 0o644) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    fd, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temporary_path = Path(temporary)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(temporary_path, mode)
        os.replace(temporary_path, path)
    finally:
        temporary_path.unlink(missing_ok=True)


def normalize_shortcut(raw: str) -> str:
    aliases = {
        "CONTROL": "CTRL",
        "CTL": "CTRL",
        "WIN": "SUPER",
        "WINDOWS": "SUPER",
        "META": "SUPER",
        "LOGO": "SUPER",
        "ESC": "ESCAPE",
        "RETURN": "ENTER",
        "SPACEBAR": "SPACE",
        "PGUP": "PAGEUP",
        "PGDN": "PAGEDOWN",
    }
    modifier_order = ("CTRL", "ALT", "SHIFT", "SUPER")
    valid_named_keys = {
        "LEFT",
        "RIGHT",
        "UP",
        "DOWN",
        "TAB",
        "ENTER",
        "ESCAPE",
        "SPACE",
        "BACKSPACE",
        "DELETE",
        "HOME",
        "END",
        "PAGEUP",
        "PAGEDOWN",
    }

    parts = [
        aliases.get(part.strip().upper(), part.strip().upper())
        for part in raw.replace(" ", "").split("+")
        if part.strip()
    ]
    if not parts:
        raise HotkeyError("Shortcut cannot be empty.")

    modifiers: list[str] = []
    keys: list[str] = []

    for part in parts:
        if part in modifier_order:
            if part not in modifiers:
                modifiers.append(part)
            continue

        if (
            re.fullmatch(r"[A-Z0-9]", part)
            or part in valid_named_keys
        ):
            keys.append(part)
            continue

        raise HotkeyError(f"Unsupported shortcut key: {part}")

    if len(keys) != 1:
        raise HotkeyError("Use modifiers plus exactly one key.")

    ordered_modifiers = [item for item in modifier_order if item in modifiers]
    return "+".join([*ordered_modifiers, keys[0]])


class Backend:
    def __init__(
        self,
        snippet_dir: Path | None = None,
        config_file: Path | None = None,
        runner: Path | None = None,
        live: bool = True,
    ) -> None:
        runtime_root = PROJECT_ROOT / "config" / "runtime"
        self.snippet_dir = snippet_dir or runtime_root / "snippets"
        self.config_file = config_file or PROJECT_ROOT / "hypr" / "text-hotkeys.lua"
        # Generated desktop bindings use the installer-managed stable launcher
        # so relocating the source checkout does not invalidate every hotkey.
        self.config_is_default = config_file is None
        self.runner = (
            runner
            if runner is not None
            else Path.home() / ".local" / "bin" / "text-hotkey"
        )
        self.live = live

    def load_entries(self) -> list[Entry]:
        self.snippet_dir.mkdir(parents=True, exist_ok=True)
        entries: list[Entry] = []
        for path in self.snippet_dir.glob("*.txt"):
            match = FILE_RE.fullmatch(path.name)
            if not match:
                continue
            # Numeric Alt layers belong to clipboard history and code combos.
            if match.group("token").isdigit():
                continue
            hotkey_id = path.stem
            try:
                key = id_to_key(hotkey_id)
            except HotkeyError:
                continue
            entries.append(
                Entry(
                    hotkey_id=hotkey_id,
                    key=key,
                    path=path,
                    text=path.read_text(encoding="utf-8"),
                )
            )
        return sorted(entries, key=sort_key)

    def generated_config(self) -> bytes:
        lines = ["-- Generated by HOTKEY-TO-TEXT. Do not edit manually."]
        provider = "env YESKO_HYPRLAND_CONFIG_PROVIDER=lua"

        # The normal desktop launcher is installer-managed and stable across
        # checkout relocations. Keep the generated source user-portable rather
        # than embedding the current account's absolute home directory.
        runner_command = (
            "$HOME/.local/bin/text-hotkey"
            if self.config_is_default
            else str(self.runner)
        )

        caps_entries = self.load_entries()
        plugin = PROJECT_ROOT / "build" / "caps-text.so"
        if self.config_is_default:
            lines.append('hl.plugin.load(os.getenv("HOME") .. "/.local/lib/yesko-control/caps-text.so")')
        else:
            lines.append(f"hl.plugin.load({json.dumps(str(plugin))})")
        # Hyprland's initial config.reloaded precedes PluginSystem creation.
        # Loading a config plugin rebuilds the Lua state and emits reload again.
        # Timers and event subscriptions from the old state are disposed by Hyprland.
        lines.extend([
            "local configured = false",
            "local pending = false",
            "local function configureWhenReady()",
            "    if configured then return true end",
            "    local api = hl.plugin.yesko_text",
            '    if not api or type(api.configure) ~= "function" then return false end',
            "    api.configure({",
        ])
        for entry in caps_entries:
            command = json.dumps(f"{provider} {runner_command} {entry.hotkey_id}")
            lines.append(f"        [{json.dumps(entry.hotkey_id)}] = {command},")
        for number in range(10):
            history = 10 if number == 0 else number
            lines.append(f'        ["alt-{number}"] = {json.dumps(f"{provider} {runner_command} history-{history}")},')
            lines.append(f'        ["alt-caps-{number}"] = {json.dumps(f"{provider} $HOME/.local/bin/yesko-macro play --slot {number}")},')
        lines.extend([
            "    })",
            "    configured = true",
            "    return true",
            "end",
            'hl.on("config.reloaded", function()',
            "    if configureWhenReady() or pending then return end",
            "    pending = true",
            "    -- The event loop starts only after PluginSystem initialization.",
            "    hl.timer(function()",
            "        pending = false",
            '        assert(configureWhenReady(), "Caps plugin is unavailable after initialization")',
            '    end, { timeout = 1, type = "oneshot" })',
            "end)",
        ])
        return ("\n".join(lines) + "\n").encode()

    def _run(self, *args: str) -> subprocess.CompletedProcess[str]:
        command: tuple[str, ...] = args
        if self.live and args and args[0] == "hyprctl":
            command = (
                "bash",
                "-c",
                'source "$1" || exit 66; '
                'yesko_load_hyprland_environment hotkey-python || exit 69; '
                'shift; exec "$@"',
                "yesko-hotkey",
                str(HYPRLAND_SESSION_HELPER),
                *args,
            )
        try:
            return subprocess.run(
                command,
                check=False,
                text=True,
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
            )
        except OSError as error:
            raise HotkeyError(f"Could not run {args[0]}: {error}") from error

    def _live_binds(self) -> list[dict[str, object]]:
        """Read bindings across current and legacy hyprctl JSON flag orders."""
        errors: list[str] = []
        for command in (("hyprctl", "-j", "binds"), ("hyprctl", "binds", "-j")):
            result = self._run(*command)
            if result.returncode:
                errors.append(result.stdout.strip())
                continue
            try:
                parsed = json.loads(result.stdout)
            except json.JSONDecodeError:
                errors.append("invalid JSON")
                continue
            if isinstance(parsed, list) and all(isinstance(item, dict) for item in parsed):
                return parsed
            errors.append("unexpected bind data")
        detail = next((error for error in errors if error), "unknown error")
        raise HotkeyError(f"Could not inspect Hyprland binds: {detail}")

    @staticmethod
    def _snapshot(paths: set[Path]) -> dict[Path, bytes | None]:
        return {path: path.read_bytes() if path.exists() else None for path in paths}

    @staticmethod
    def _restore(snapshot: dict[Path, bytes | None]) -> None:
        for path, data in snapshot.items():
            if data is None:
                path.unlink(missing_ok=True)
            else:
                atomic_write(path, data)

    def _reload_and_verify(self) -> None:
        if not self.live:
            return
        reload_result = self._run("hyprctl", "reload")
        if reload_result.returncode:
            raise HotkeyError(f"Hyprland reload failed: {reload_result.stdout.strip()}")
        errors = self._run("hyprctl", "configerrors")
        if errors.returncode or errors.stdout.strip():
            raise HotkeyError(f"Hyprland config error: {errors.stdout.strip()}")
        caps_count = len(self.load_entries()) + 20
        if caps_count:
            status = self._run("hyprctl", "yesko-caps-status")
            if status.returncode or status.stdout.strip() != f"ready mappings={caps_count}":
                raise HotkeyError("Caps text engine verification failed: " + status.stdout.strip())

    def regenerate(self) -> None:
        self._ensure_caps_plugin()
        snapshot = self._snapshot({self.config_file})
        try:
            atomic_write(self.config_file, self.generated_config())
            self._reload_and_verify()
        except Exception:
            self._restore(snapshot)
            if self.live:
                self._run("hyprctl", "reload")
            raise

    def _ensure_caps_plugin(self, key: str = "") -> None:
        if not self.live:
            return
        result = self._run("make", "-C", str(PROJECT_ROOT), "all")
        if result.returncode:
            raise HotkeyError("Caps text plugin build failed: " + result.stdout.strip())
        link = Path.home() / ".local/lib/yesko-control/caps-text.so"
        link.parent.mkdir(parents=True, exist_ok=True)
        if link.exists() and not link.is_symlink():
            raise HotkeyError("Caps plugin target must be a managed symlink")
        link.unlink(missing_ok=True)
        link.symlink_to(PROJECT_ROOT / "build/caps-text.so")

    def save(self, old_id: str | None, key: str, text: str) -> Entry:
        key = normalize_key(key)
        normalized_text = text.replace("\r\n", "\n").replace("\r", "\n").rstrip("\n")
        if not normalized_text.strip():
            raise HotkeyError("Text cannot be empty.")
        new_id = key_to_id(key)
        self._ensure_caps_plugin(key)
        entries = {entry.hotkey_id: entry for entry in self.load_entries()}
        if new_id in entries and new_id != old_id:
            raise HotkeyError(f"{shortcut_label(key)} already exists.")

        if old_id:
            id_to_key(old_id)
        old_path = self.snippet_dir / f"{old_id}.txt" if old_id else None
        new_path = self.snippet_dir / f"{new_id}.txt"
        affected = {new_path, self.config_file}
        if old_path:
            affected.add(old_path)
        snapshot = self._snapshot(affected)
        try:
            atomic_write(new_path, normalized_text.encode("utf-8"))
            if old_path and old_path != new_path:
                old_path.unlink(missing_ok=True)
            atomic_write(self.config_file, self.generated_config())
            self._reload_and_verify()
        except Exception:
            self._restore(snapshot)
            if self.live:
                self._run("hyprctl", "reload")
            raise
        return next(entry for entry in self.load_entries() if entry.hotkey_id == new_id)

    def delete(self, hotkey_id: str) -> None:
        id_to_key(hotkey_id)
        path = self.snippet_dir / f"{hotkey_id}.txt"
        if not path.exists():
            raise HotkeyError("Hotkey no longer exists.")
        snapshot = self._snapshot({path, self.config_file})
        try:
            path.unlink()
            atomic_write(self.config_file, self.generated_config())
            self._reload_and_verify()
        except Exception:
            self._restore(snapshot)
            if self.live:
                self._run("hyprctl", "reload")
            raise


@dataclasses.dataclass
class Event:
    name: str
    value: str = ""


def decode_csi(sequence: bytes) -> str:
    """Return a normalized event name for one complete CSI sequence."""
    if sequence == b"\x1b[3~":
        return "delete"
    if re.fullmatch(br"\x1b\[27(?:;[0-9:]+)*u", sequence):
        return "escape"
    if re.fullmatch(br"\x1b\[13;2(?:(?::|;)\d+)*u", sequence):
        return "shift_enter"
    arrows = {
        b"A": "up",
        b"B": "down",
        b"C": "right",
        b"D": "left",
        b"H": "home",
        b"F": "end",
    }
    return arrows.get(sequence[-1:], "control")


class Terminal:
    PASTE_START = b"\x1b[200~"
    PASTE_END = b"\x1b[201~"

    def __init__(self) -> None:
        self.fd = sys.stdin.fileno()
        self.original: list[int] | None = None
        self.buffer = bytearray()
        self.pet = dashboard_pet()

    def __enter__(self) -> "Terminal":
        if not sys.stdin.isatty() or not sys.stdout.isatty():
            raise HotkeyError("The interactive manager needs a terminal.")
        self.original = termios.tcgetattr(self.fd)
        tty.setraw(self.fd)
        self.write("\x1b[?1049h\x1b[?25l\x1b[?2004h\x1b[>1u")
        return self

    def __exit__(self, *_: object) -> None:
        if self.pet is not None:
            self.pet.clear()
        self.write(f"{RESET}\x1b[<u\x1b[?2004l\x1b[?25h\x1b[?1049l")
        if self.original is not None:
            termios.tcsetattr(self.fd, termios.TCSADRAIN, self.original)

    @staticmethod
    def size() -> tuple[int, int]:
        size = shutil.get_terminal_size((90, 28))
        return size.lines, size.columns

    @staticmethod
    def write(text: str) -> None:
        sys.stdout.write(text)
        sys.stdout.flush()

    def draw(
        self,
        lines: list[str],
        *,
        branded: bool = False,
        pet_pose: str = "idle",
        above_divider_lines: int = 0,
    ) -> None:
        height, width = self.size()
        if self.pet is not None:
            self.pet.clear()
        if branded:
            lines = dashboard_brand_page(lines)
        footer_start = next(
            (
                index
                for index in range(len(lines) - 1, -1, -1)
                if "Esc" in ANSI_RE.sub("", lines[index]) or "←" in ANSI_RE.sub("", lines[index])
            ),
            None,
        )
        if footer_start is not None:
            footer = lines[footer_start:]
            before_footer = lines[:footer_start]
            above_divider = (
                before_footer[-above_divider_lines:] if above_divider_lines else []
            )
            body = (
                before_footer[:-above_divider_lines]
                if above_divider_lines
                else before_footer
            )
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
                f"{DIM}{'─' * max(1, width - 1)}{RESET}",
                *footer,
            ]
        rendered = [truncate(line, max(width - 1, 1)) for line in lines[:height]]
        self.write("\x1b[2J\x1b[H" + "\r\n".join(rendered) + RESET)
        if branded and self.pet is not None:
            self.pet.show(pet_pose, height, width)

    def _read_more(self, timeout: float | None = None) -> bool:
        if timeout is not None:
            ready, _, _ = select.select([self.fd], [], [], timeout)
            if not ready:
                return False
        chunk = os.read(self.fd, 4096)
        if not chunk:
            raise EOFError
        self.buffer.extend(chunk)
        return True

    def _utf8_character(self) -> str | None:
        if not self.buffer:
            return None
        first = self.buffer[0]
        length = 1
        if first & 0xE0 == 0xC0:
            length = 2
        elif first & 0xF0 == 0xE0:
            length = 3
        elif first & 0xF8 == 0xF0:
            length = 4
        while len(self.buffer) < length:
            self._read_more()
        data = bytes(self.buffer[:length])
        try:
            character = data.decode("utf-8")
        except UnicodeDecodeError:
            del self.buffer[0]
            return ""
        del self.buffer[:length]
        return character

    def read_event(self) -> Event:
        while not self.buffer:
            self._read_more()

        if self.buffer.startswith(self.PASTE_START):
            while self.PASTE_END not in self.buffer:
                self._read_more()
            start = len(self.PASTE_START)
            end = self.buffer.index(self.PASTE_END)
            data = bytes(self.buffer[start:end])
            del self.buffer[: end + len(self.PASTE_END)]
            return Event("paste", data.decode("utf-8", errors="replace"))

        known = (
            (b"\x1b[A", "up"), (b"\x1b[B", "down"),
            (b"\x1b[C", "right"), (b"\x1b[D", "left"),
            (b"\x1b[H", "home"), (b"\x1b[F", "end"),
            (b"\x1b[3~", "delete"), (b"\x1b[13;2u", "shift_enter"),
        )
        for sequence, name in known:
            if self.buffer.startswith(sequence):
                del self.buffer[: len(sequence)]
                return Event(name)

        if self.buffer.startswith(b"\x1b["):
            while True:
                final_index = next(
                    (index for index, byte in enumerate(self.buffer[2:], start=2) if 0x40 <= byte <= 0x7E),
                    None,
                )
                if final_index is not None:
                    sequence = bytes(self.buffer[: final_index + 1])
                    if sequence == self.PASTE_START:
                        while self.PASTE_END not in self.buffer[final_index + 1 :]:
                            self._read_more()
                        end = self.buffer.index(self.PASTE_END, final_index + 1)
                        data = bytes(self.buffer[final_index + 1 : end])
                        del self.buffer[: end + len(self.PASTE_END)]
                        return Event("paste", data.decode("utf-8", errors="replace"))
                    del self.buffer[: final_index + 1]
                    name = decode_csi(sequence)
                    if name == "escape":
                        raise ExitRequested
                    return Event(name)
                if not self._read_more(0.05):
                    del self.buffer[0]
                    raise ExitRequested

        byte = self.buffer[0]
        if byte == 0x1B:
            if len(self.buffer) == 1 and self._read_more(0.05):
                return self.read_event()
            del self.buffer[0]
            raise ExitRequested
        del self.buffer[0]
        if byte in (0x0D, 0x0A):
            return Event("enter")
        if byte in (0x7F, 0x08):
            return Event("backspace")
        if byte == 0x03:
            raise ExitRequested
        if byte == 0x0E:
            return Event("shift_enter")
        if byte < 0x20:
            return Event("control")
        self.buffer.insert(0, byte)
        character = self._utf8_character()
        return Event("text", character or "")


class TextEditor:
    def __init__(self, text: str = "") -> None:
        normalized = text.replace("\r\n", "\n").replace("\r", "\n").rstrip("\n")
        self.lines = normalized.split("\n") if normalized else [""]
        self.row = len(self.lines) - 1
        self.col = len(self.lines[self.row])
        self.view = 0

    def value(self) -> str:
        return "\n".join(self.lines)

    def insert(self, text: str) -> None:
        text = text.replace("\r\n", "\n").replace("\r", "\n")
        before = self.lines[self.row][: self.col]
        after = self.lines[self.row][self.col :]
        parts = text.split("\n")
        if len(parts) == 1:
            self.lines[self.row] = before + parts[0] + after
            self.col += len(parts[0])
            return
        replacement = [before + parts[0], *parts[1:-1], parts[-1] + after]
        self.lines[self.row : self.row + 1] = replacement
        self.row += len(replacement) - 1
        self.col = len(parts[-1])

    def newline(self) -> None:
        line = self.lines[self.row]
        self.lines[self.row : self.row + 1] = [line[: self.col], line[self.col :]]
        self.row += 1
        self.col = 0

    def handle(self, event: Event) -> None:
        if event.name in {"text", "paste"}:
            self.insert(event.value)
        elif event.name == "shift_enter":
            self.newline()
        elif event.name == "backspace":
            if self.col:
                line = self.lines[self.row]
                self.lines[self.row] = line[: self.col - 1] + line[self.col :]
                self.col -= 1
            elif self.row:
                previous_length = len(self.lines[self.row - 1])
                self.lines[self.row - 1] += self.lines.pop(self.row)
                self.row -= 1
                self.col = previous_length
        elif event.name == "delete":
            line = self.lines[self.row]
            if self.col < len(line):
                self.lines[self.row] = line[: self.col] + line[self.col + 1 :]
            elif self.row + 1 < len(self.lines):
                self.lines[self.row] += self.lines.pop(self.row + 1)
        elif event.name == "left":
            if self.col:
                self.col -= 1
            elif self.row:
                self.row -= 1
                self.col = len(self.lines[self.row])
        elif event.name == "right":
            if self.col < len(self.lines[self.row]):
                self.col += 1
            elif self.row + 1 < len(self.lines):
                self.row += 1
                self.col = 0
        elif event.name == "up" and self.row:
            self.row -= 1
            self.col = min(self.col, len(self.lines[self.row]))
        elif event.name == "down" and self.row + 1 < len(self.lines):
            self.row += 1
            self.col = min(self.col, len(self.lines[self.row]))
        elif event.name == "home":
            self.col = 0
        elif event.name == "end":
            self.col = len(self.lines[self.row])


class App:
    def __init__(self, terminal: Terminal, backend: Backend) -> None:
        self.terminal = terminal
        self.backend = backend

    def wait_message(
        self,
        title: str,
        message: str,
        error: bool = False,
    ) -> None:
        color = "\x1b[31m" if error else CYAN

        while True:
            self.terminal.draw(
                [
                    "",
                    f"  {color}{BOLD}{title}{RESET}",
                    "",
                    f"  {message}",
                    "",
                    nav_footer(action="Үргэлжлүүлэх"),
                ],
                branded=True,
                pet_pose="cry" if error else "heart",
            )

            event = self.terminal.read_event()

            if event.name in {
                "enter",
                "right",
                "left",
            }:
                return

    def show_help(self) -> None:
        while True:
            _height, width = self.terminal.size()
            self.terminal.draw(
                help_lines(
                    [
                        ("↑ / ↓", "Цэсний мөр сонгоно"),
                        ("1 / 2", "Шууд цэс сонгоно"),
                        ("Enter / →", "Сонгосон цэсийг нээнэ"),
                        ("←", "Нүүр рүү буцна"),
                    ],
                    width,
                ),
                branded=True,
                pet_pose="question",
            )
            event = self.terminal.read_event()
            if event.name in {"enter", "right", "left"}:
                return
            if event.name == "text" and event.value == "?":
                return

    def main_menu(self) -> None:
        selected = 0
        options = [
            MenuItem("Товчлол нэмэх", "Alt, Alt+Caps дээр текст онооно"),
            MenuItem("Товчлолын жагсаалт", "Одоогийн saved text hotkey-ууд"),
        ]
        while True:
            _height, width = self.terminal.size()
            detail_lines = menu_detail_lines(options, selected, width)
            lines = (
                page_header(
                    "HOTKEY-TO-TEXT",
                    path=("Нүүр", "Текстийн товчлол"),
                    helper="Alt эсвэл Alt+Caps + үсэг",
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [*detail_lines, nav_footer(action="Нээх")]
            )
            self.terminal.draw(
                lines,
                branded=True,
                pet_pose="shy",
                above_divider_lines=len(detail_lines),
            )
            event = self.terminal.read_event()
            if event.name == "up":
                selected = (selected - 1) % len(options)
            elif event.name == "down":
                selected = (selected + 1) % len(options)
            elif event.name == "text" and event.value in {"1", "2"}:
                selected = int(event.value) - 1
                self.open_main_option(selected)
            elif event.name == "text" and event.value == "?":
                self.show_help()
            elif event.name in {"enter", "right"}:
                self.open_main_option(selected)
            elif event.name == "left":
                raise BackRequested
            elif event.name == "escape":
                return

    def open_main_option(self, selected: int) -> None:
        if selected == 0:
            self.add_flow()
        elif selected == 1:
            self.list_view()

    def render_editor(self, title: str, editor: TextEditor, status: str = "") -> None:
        height, width = self.terminal.size()
        brand_height = 10
        body_height = max(3, height - 9 - brand_height)
        if editor.row < editor.view:
            editor.view = editor.row
        elif editor.row >= editor.view + body_height:
            editor.view = editor.row - body_height + 1
        editor.view = max(0, min(editor.view, max(0, len(editor.lines) - body_height)))
        content_width = max(8, width - 9)
        lines = ["", f"  {CYAN}{BOLD}{title}{RESET}", "", "  Text:"]
        for row_index in range(editor.view, min(len(editor.lines), editor.view + body_height)):
            logical = editor.lines[row_index]
            horizontal = 0
            if row_index == editor.row and editor.col >= content_width:
                horizontal = editor.col - content_width + 1
            segment = logical[horizontal : horizontal + content_width]
            prefix = f"  {row_index + 1:>3} │ "
            if row_index == editor.row:
                cursor = editor.col - horizontal
                if 0 <= cursor <= len(segment):
                    current = segment[cursor : cursor + 1] or " "
                    segment = segment[:cursor] + INVERSE + current + RESET + segment[cursor + len(current) :]
            lines.append(prefix + segment)
        lines.extend([
            "",
            f"  {DIM}←/→ Cursor   Enter Continue   Shift+Enter New line   Esc Exit{RESET}",
        ])
        if status:
            lines.append(f"  \x1b[31m{status}{RESET}")
        self.terminal.draw(lines, branded=True, pet_pose="side")

    def edit_text(self, title: str, initial: str = "") -> str | None:
        editor = TextEditor(initial)
        status = ""
        while True:
            self.render_editor(title, editor, status)
            status = ""
            event = self.terminal.read_event()
            if event.name == "enter":
                if editor.value().strip():
                    return editor.value()
                status = "Text cannot be empty."
            elif event.name == "escape":
                return None
            else:
                editor.handle(event)

    def choose_key(self, initial: str = "") -> str | None:
        value = initial
        status = ""
        while True:
            warning = ""
            lines = [
                "",
                f"  {CYAN}{BOLD}Choose Hotkey{RESET}",
                "",
                f"  [ {BOLD}{value}{RESET} ]",
                "",
                f"  {DIM}Alt+A · Alt+Caps+A · A-Z{RESET}",
                f"  {DIM}Enter/→ Save   ← Back   Esc Exit{RESET}",
            ]
            if warning:
                lines.extend(["", f"  \x1b[33m{warning}{RESET}"])
            if status:
                lines.extend(["", f"  \x1b[31m{status}{RESET}"])
            self.terminal.draw(lines, branded=True, pet_pose="question")
            event = self.terminal.read_event()
            if event.name == "left":
                return None
            if event.name == "backspace":
                value = value[:-1]
            elif event.name == "text" and (event.value.isalnum() or event.value in "+ ") and len(value) < 24:
                value += event.value.upper()
            elif event.name in {"enter", "right"}:
                try:
                    return normalize_key(value)
                except HotkeyError as error:
                    status = str(error)

    def add_flow(self) -> None:
        text = self.edit_text("Add Hotkey")
        if text is None:
            return
        while True:
            key = self.choose_key()
            if key is None:
                text = self.edit_text("Add Hotkey", text)
                if text is None:
                    return
                continue
            try:
                entry = self.backend.save(None, key, text)
            except HotkeyError as error:
                self.wait_message("Could not create hotkey", str(error), error=True)
                return
            self.wait_message("Hotkey created", f"{shortcut_label(entry.key)} is active.")
            return

    def edit_flow(self, entry: Entry) -> None:
        text = self.edit_text(f"Edit {shortcut_label(entry.key)}", entry.text)
        if text is None:
            return
        while True:
            key = self.choose_key(entry.key)
            if key is None:
                text = self.edit_text(f"Edit {shortcut_label(entry.key)}", text)
                if text is None:
                    return
                continue
            try:
                updated = self.backend.save(entry.hotkey_id, key, text)
            except HotkeyError as error:
                self.wait_message("Could not update hotkey", str(error), error=True)
                return
            self.wait_message("Hotkey updated", f"{shortcut_label(updated.key)} is active.")
            return

    def confirm_delete(self, entry: Entry) -> bool:
        selected = 0
        options = ["No", "Yes"]
        while True:
            lines = ["", f"  {CYAN}{BOLD}Delete {shortcut_label(entry.key)}?{RESET}", ""]
            for index, label in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(f"  {style}{marker} {label}{RESET}")
            lines.extend(["", f"  {DIM}↑/↓ Select   Enter/→ Confirm   ← Back   Esc Exit{RESET}"])
            self.terminal.draw(lines, branded=True, pet_pose="cry")
            event = self.terminal.read_event()
            if event.name == "up":
                selected = (selected - 1) % 2
            elif event.name == "down":
                selected = (selected + 1) % 2
            elif event.name == "left":
                return False
            elif event.name in {"enter", "right"}:
                return selected == 1

    def list_view(self) -> None:
        selected = 0
        offset = 0
        while True:
            entries = self.backend.load_entries()
            if not entries:
                self.terminal.draw(
                    [
                        "", f"  {CYAN}{BOLD}Hotkey   Text{RESET}", "",
                        f"  {DIM}No hotkeys yet.{RESET}", "",
                        f"  {DIM}← Back   Esc Exit{RESET}",
                    ],
                    branded=True,
                    pet_pose="side",
                )
                event = self.terminal.read_event()
                if event.name == "left":
                    return
                continue
            selected = min(selected, len(entries) - 1)
            height, width = self.terminal.size()
            brand_height = 10
            page_size = max(3, height - 7 - brand_height)
            if selected < offset:
                offset = selected
            elif selected >= offset + page_size:
                offset = selected - page_size + 1
            preview_width = max(8, width - 19)
            lines = ["", f"  {CYAN}{BOLD}  Hotkey   Text{RESET}", ""]
            for index in range(offset, min(len(entries), offset + page_size)):
                entry = entries[index]
                marker = ">" if index == selected else " "
                style = f"{RESET}{CYAN}{BOLD}" if index == selected else f"{RESET}{DIM}"
                preview = truncate(one_line_preview(entry.text), preview_width)
                lines.append(f"  {style}{marker} {shortcut_label(entry.key):<16} {preview}{RESET}")
            lines.extend(["", f"  {DIM}↑/↓ Select   Enter/→ Edit   q Delete   ← Back   Esc Exit{RESET}"])
            self.terminal.draw(lines, branded=True, pet_pose="side")
            event = self.terminal.read_event()
            if event.name == "up":
                selected = (selected - 1) % len(entries)
            elif event.name == "down":
                selected = (selected + 1) % len(entries)
            elif event.name in {"enter", "right"}:
                self.edit_flow(entries[selected])
            elif event.name == "text" and event.value.lower() == "q":
                entry = entries[selected]
                if self.confirm_delete(entry):
                    try:
                        self.backend.delete(entry.hotkey_id)
                    except HotkeyError as error:
                        self.wait_message("Could not delete hotkey", str(error), error=True)
                    else:
                        self.wait_message("Hotkey deleted", f"{shortcut_label(entry.key)} was removed.")
            elif event.name == "left":
                return


def self_test() -> None:
    assert normalize_key(" f ") == "ALT+F"
    assert normalize_key("alt+caps+q") == "ALT+CAPS+Q"
    assert key_to_id("Alt+Caps+Q") == "alt-caps-q"
    assert id_to_key("alt-c") == "ALT+C"
    assert truncate("abcdefgh", 6) == "abc..."
    colored = truncate(f"{CYAN}{BOLD}abcdefgh{RESET}", 6)
    assert ANSI_RE.sub("", colored) == "abc..."
    assert colored.endswith(RESET)
    assert decode_csi(b"\x1b[1;2A") == "up"
    assert decode_csi(b"\x1b[1;1:3B") == "down"
    assert decode_csi(b"\x1b[27u") == "escape"
    assert decode_csi(b"\x1b[27;1:3u") == "escape"
    assert decode_csi(b"\x1b[13;2u") == "shift_enter"
    assert normalize_shortcut("ctrl + shift + v") == "CTRL+SHIFT+V"
    assert normalize_shortcut("alt+left") == "ALT+LEFT"
    with tempfile.TemporaryDirectory(prefix="hotkey-self-test.") as directory:
        root = Path(directory)
        snippets = root / "snippets"
        config = root / "text-hotkeys.lua"
        backend = Backend(snippets, config, Path("/tmp/text-hotkey-runner"), live=False)
        created = backend.save(None, "A", "hello")
        assert created.text == "hello"
        generated = config.read_text()
        assert 'ALT + A' not in generated
        assert all(f'["alt-{slot}"]' in generated for slot in range(10))
        assert 'hl.plugin.load(' in generated
        assert '["alt-a"]' in generated
        assert generated.count("env YESKO_HYPRLAND_CONFIG_PROVIDER=lua") == 21

        portable_backend = Backend(
            snippet_dir=snippets,
            live=False,
        )
        portable_generated = portable_backend.generated_config().decode("utf-8")
        assert "$HOME/.local/bin/text-hotkey" in portable_generated
        assert str(Path.home() / ".local" / "bin" / "text-hotkey") not in portable_generated

        custom_backend = Backend(
            snippet_dir=snippets,
            config_file=config,
            runner=Path("/tmp/text-hotkey-runner"),
            live=False,
        )
        custom_generated = custom_backend.generated_config().decode("utf-8")
        assert "/tmp/text-hotkey-runner" in custom_generated
        updated = backend.save("alt-a", "B", "line 1\nline 2")
        assert updated.hotkey_id == "alt-b"
        assert updated.text == "line 1\nline 2"
        assert not (snippets / "alt-a.txt").exists()
        backend.delete("alt-b")
        assert backend.load_entries() == []
        assert "hl.plugin.load" in config.read_text()  # history and combos remain configured

        backend.save(None, "C", "original")
        original_snippet = (snippets / "alt-c.txt").read_bytes()
        original_config = config.read_bytes()

        def fail_verification() -> None:
            raise HotkeyError("simulated verification failure")

        backend._reload_and_verify = fail_verification  # type: ignore[method-assign]
        try:
            backend.save("alt-c", "C", "changed")
        except HotkeyError as error:
            assert "simulated verification failure" in str(error)
        else:
            raise AssertionError("save rollback test did not fail")
        assert (snippets / "alt-c.txt").read_bytes() == original_snippet
        assert config.read_bytes() == original_config

        try:
            backend.delete("alt-c")
        except HotkeyError as error:
            assert "simulated verification failure" in str(error)
        else:
            raise AssertionError("delete rollback test did not fail")
        assert (snippets / "alt-c.txt").read_bytes() == original_snippet
        assert config.read_bytes() == original_config
    print("PASS: hotkey self-test")


def runtime_probe() -> int:
    """Read the live hotkey path once; it does not paste or start a service."""
    backend = Backend(live=True)
    issues: list[str] = []

    if not backend.config_file.is_file():
        issues.append(f"generated Lua binding file is missing: {backend.config_file}")
    if not backend.runner.is_file() or not os.access(backend.runner, os.X_OK):
        issues.append(f"runner is not executable: {backend.runner}")

    caps_count = len(backend.load_entries()) + 20
    if caps_count:
        status = backend._run("hyprctl", "yesko-caps-status")
        if status.returncode or status.stdout.strip() != f"ready mappings={caps_count}":
            issues.append("Caps engine: " + status.stdout.strip())

    try:
        bridge = subprocess.run(
            [str(backend.runner), "--probe-session"],
            check=False,
            text=True,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            timeout=5,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        issues.append(f"session bridge probe failed: {error}")
    else:
        if bridge.returncode or "PASS:" not in bridge.stdout:
            detail = bridge.stdout.strip() or f"exit {bridge.returncode}"
            issues.append("session bridge: " + detail)

    print("HOTKEY RUNTIME PROBE")
    if issues:
        for issue in issues:
            print("FAIL: " + issue)
        return 1
    print("PASS: live Caps engine, session bridge, and runner are ready")
    print("Physical paste only: run 'doc --hotkey-test' in the focused terminal.")
    return 0


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Manage Alt and Alt+Caps text hotkeys.")
    parser.add_argument("--list", action="store_true", help="print configured hotkeys")
    parser.add_argument("--regenerate", action="store_true", help="regenerate and verify Hyprland config")
    parser.add_argument("--probe", action="store_true", help="check the live hotkey path without pasting")
    parser.add_argument("--self-test", action="store_true", help=argparse.SUPPRESS)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.probe:
        return runtime_probe()
    backend = Backend(live=os.environ.get("TEXT_HOTKEY_NO_LIVE") != "1")
    if args.list:
        for entry in backend.load_entries():
            print(f"{shortcut_label(entry.key)}\t{one_line_preview(entry.text)}")
        return 0
    if args.regenerate:
        try:
            backend.regenerate()
        except HotkeyError as error:
            print(f"hotkey: {error}", file=sys.stderr)
            return 1
        print("Text hotkey config regenerated and verified.")
        return 0
    old_handlers = {
        signum: signal.getsignal(signum) for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
    }
    def stop_cleanly(_signum: int, _frame: object) -> None:
        raise KeyboardInterrupt

    for signum in old_handlers:
        signal.signal(signum, stop_cleanly)
    try:
        with Terminal() as terminal:
            app = App(terminal, backend)
            app.main_menu()
    except BackRequested:
        return 129
    except (KeyboardInterrupt, ExitRequested):
        return 130
    except (HotkeyError, EOFError) as error:
        print(f"hotkey: {error}", file=sys.stderr)
        return 1
    finally:
        for signum, handler in old_handlers.items():
            signal.signal(signum, handler)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
