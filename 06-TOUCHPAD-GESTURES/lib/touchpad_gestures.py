#!/usr/bin/env python3
"""Manage the event-driven raw touchpad gesture reader and its master state."""

from __future__ import annotations

import argparse
from dataclasses import dataclass
import json
import math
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
from pathlib import Path


PROJECT_ROOT = Path(__file__).resolve().parents[1]
DASHBOARD_SOURCE = PROJECT_ROOT.parent / "01-CLI-DESIGN" / "src"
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
CONFIG = PROJECT_ROOT / "config" / "runtime" / "touchpad-gestures.conf"
LUA_CONFIG = PROJECT_ROOT / "config" / "runtime" / "touchpad-gestures.lua"
FOUR_FINGER_CONFIG = PROJECT_ROOT / "config" / "runtime" / "four-finger-tap.conf"
FOUR_FINGER_READER = PROJECT_ROOT / "bin" / "four-finger-tap"
FOUR_FINGER_BUILD = PROJECT_ROOT / "scripts" / "build-four-finger-tap"
ENABLED_TEMPLATE = (
    PROJECT_ROOT / "config" / "runtime-templates" / "touchpad-enabled.conf"
)
DISABLED_TEMPLATE = (
    PROJECT_ROOT / "config" / "runtime-templates" / "touchpad-disabled.conf"
)
LUA_ENABLED_TEMPLATE = (
    PROJECT_ROOT / "config" / "runtime-templates" / "touchpad-enabled.lua"
)
LUA_DISABLED_TEMPLATE = (
    PROJECT_ROOT / "config" / "runtime-templates" / "touchpad-disabled.lua"
)
PARENT_CONFIG = Path.home() / ".config" / "hypr" / "hyprland" / "gestures.conf"
LUA_PARENT_CONFIG = Path.home() / ".config" / "hypr" / "hyprland" / "gestures.lua"
SOURCE_LINE = f"source = {CONFIG}"
LUA_SOURCE_LINE = f'dofile("{LUA_CONFIG}")'
FOUR_FINGER_SERVICE = "touchpad-four-finger-tap.service"
FOUR_FINGER_UNIT = (
    Path.home() / ".config" / "systemd" / "user" / FOUR_FINGER_SERVICE
)
CALIBRATION_SAMPLES = 5
DEFAULT_MAX_TAP_MS = 450
DEFAULT_MOVEMENT_PERCENT = 2.0
_LUA_CONFIG_PROVIDER: bool | None = None

CSI = "\x1b["
RESET = f"{CSI}0m"
BOLD = f"{CSI}1m"
DIM = f"{CSI}2m"
CYAN = f"{CSI}36m"
RED = f"{CSI}31m"
def dashboard_brand_page(lines: list[str]) -> list[str]:
    from yesko_dashboard.branding import branded_page

    return branded_page(lines)


def dashboard_pet():
    from yesko_dashboard.branding import KittyPet

    return KittyPet()


class TouchpadError(RuntimeError):
    pass


class ExitRequested(RuntimeError):
    pass


@dataclass(frozen=True)
class TapSample:
    tap_ms: int
    movement_x: int
    movement_y: int
    range_x: int
    range_y: int


@dataclass(frozen=True)
class TapCalibration:
    max_tap_ms: int
    movement_percent: float


def atomic_write(path: Path, data: bytes, mode: int = 0o644) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    descriptor, temporary = tempfile.mkstemp(prefix=f".{path.name}.", dir=path.parent)
    temporary_path = Path(temporary)
    try:
        with os.fdopen(descriptor, "wb") as handle:
            handle.write(data)
            handle.flush()
            os.fsync(handle.fileno())
        os.chmod(temporary_path, mode)
        os.replace(temporary_path, path)
    finally:
        temporary_path.unlink(missing_ok=True)


def read_tap_calibration(path: Path = FOUR_FINGER_CONFIG) -> TapCalibration:
    max_tap_ms = DEFAULT_MAX_TAP_MS
    movement_percent = DEFAULT_MOVEMENT_PERCENT
    try:
        lines = path.read_text(encoding="utf-8").splitlines()
    except OSError:
        return TapCalibration(max_tap_ms, movement_percent)

    for line in lines:
        key, separator, value = line.partition("=")
        if not separator:
            continue
        if key.strip() == "max_tap_ms":
            try:
                candidate = int(value.strip())
            except ValueError:
                continue
            if 250 <= candidate <= 650:
                max_tap_ms = candidate
        elif key.strip() == "movement_percent":
            try:
                candidate = float(value.strip())
            except ValueError:
                continue
            if 0.5 <= candidate <= 5.0:
                movement_percent = candidate
    return TapCalibration(max_tap_ms, movement_percent)


def tap_calibration_data(calibration: TapCalibration) -> bytes:
    return (
        b"# Managed by `tpg calibrate`. Delete this file to use the built-in defaults.\n"
        + f"max_tap_ms={calibration.max_tap_ms}\n".encode()
        + f"movement_percent={calibration.movement_percent:.1f}\n".encode()
    )


def recommended_tap_calibration(samples: list[TapSample]) -> TapCalibration:
    if len(samples) != CALIBRATION_SAMPLES:
        raise TouchpadError(f"Calibration needs exactly {CALIBRATION_SAMPLES} taps.")

    max_tap_ms = min(650, max(250, max(sample.tap_ms for sample in samples) + 100))
    maximum_movement = max(
        max(sample.movement_x / sample.range_x, sample.movement_y / sample.range_y)
        for sample in samples
    )
    movement_percent = min(4.0, max(0.8, maximum_movement * 100 + 0.5))
    movement_percent = math.ceil((movement_percent - 1e-9) * 10) / 10
    return TapCalibration(max_tap_ms, movement_percent)


def build_four_finger_reader() -> None:
    try:
        result = subprocess.run(
            [str(FOUR_FINGER_BUILD)],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=20,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise TouchpadError(f"Could not build the four-finger tap reader: {error}") from error
    if result.returncode != 0:
        detail = result.stdout.strip() or "build failed"
        raise TouchpadError(f"Could not build the four-finger tap reader: {detail}")


def parse_tap_sample(output: str) -> TapSample:
    match = re.fullmatch(
        r"tap_ms=(\d+) movement_x=(\d+) movement_y=(\d+) range_x=(\d+) range_y=(\d+)\s*",
        output,
    )
    if match is None:
        raise TouchpadError("The four-finger tap reader returned an invalid sample.")
    values = tuple(int(value) for value in match.groups())
    sample = TapSample(*values)
    if not 30 <= sample.tap_ms <= 1_200 or sample.range_x <= 0 or sample.range_y <= 0:
        raise TouchpadError("That tap was not a short stationary sample. Try again.")
    return sample


def capture_tap_sample() -> TapSample:
    try:
        result = subprocess.run(
            [str(FOUR_FINGER_READER), "--capture"],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=20,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise TouchpadError(
            "No four-finger tap was captured within 20 seconds. Start calibration again."
        ) from error
    if result.returncode != 0:
        detail = result.stderr.strip() or result.stdout.strip() or "reader failed"
        raise TouchpadError(f"Could not capture a four-finger tap: {detail}")
    return parse_tap_sample(result.stdout)


def gestures_enabled(
    config_path: Path | None = None,
    enabled_template: Path | None = None,
) -> bool:
    if config_path is None or enabled_template is None:
        config_path, _, enabled_template, _, _ = gesture_runtime()
    try:
        return config_path.read_bytes() == enabled_template.read_bytes()
    except OSError:
        return False


def run_hyprctl(*args: str) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            ["hyprctl", *args],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=2,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise TouchpadError(f"Could not contact Hyprland: {error}") from error


def lua_config_provider() -> bool:
    global _LUA_CONFIG_PROVIDER
    if _LUA_CONFIG_PROVIDER is None:
        result = run_hyprctl("systeminfo")
        _LUA_CONFIG_PROVIDER = result.returncode == 0 and "configProvider: lua" in result.stdout
    return _LUA_CONFIG_PROVIDER


def gesture_runtime() -> tuple[Path, Path, Path, Path, str]:
    if lua_config_provider():
        return (
            LUA_CONFIG,
            LUA_PARENT_CONFIG,
            LUA_ENABLED_TEMPLATE,
            LUA_DISABLED_TEMPLATE,
            LUA_SOURCE_LINE,
        )
    return CONFIG, PARENT_CONFIG, ENABLED_TEMPLATE, DISABLED_TEMPLATE, SOURCE_LINE


def run_systemctl(*args: str) -> subprocess.CompletedProcess[str]:
    try:
        return subprocess.run(
            ["systemctl", "--user", *args],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            timeout=4,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        raise TouchpadError(f"Could not contact the user service manager: {error}") from error


def four_finger_tap_active() -> bool:
    try:
        return run_systemctl("is-active", "--quiet", FOUR_FINGER_SERVICE).returncode == 0
    except TouchpadError:
        return False


def set_four_finger_tap(enabled: bool) -> None:
    if not FOUR_FINGER_UNIT.is_file():
        raise TouchpadError(
            "Four-finger tap service is not installed. Run the Dashboard installer."
        )
    command = "enable" if enabled else "disable"
    result = run_systemctl(command, "--now", FOUR_FINGER_SERVICE)
    if result.returncode != 0:
        detail = result.stdout.strip() or "systemctl failed"
        raise TouchpadError(f"Could not {command} four-finger tap: {detail}")


def restart_four_finger_tap() -> None:
    if not FOUR_FINGER_UNIT.is_file():
        raise TouchpadError(
            "Four-finger tap service is not installed. Run the Dashboard installer."
        )
    result = run_systemctl("restart", FOUR_FINGER_SERVICE)
    if result.returncode != 0 or not four_finger_tap_active():
        detail = result.stdout.strip() or "systemctl failed"
        raise TouchpadError(f"Could not restart four-finger tap: {detail}")


def stop_four_finger_tap() -> None:
    result = run_systemctl("stop", FOUR_FINGER_SERVICE)
    if result.returncode != 0 or four_finger_tap_active():
        detail = result.stdout.strip() or "systemctl failed"
        raise TouchpadError(f"Could not pause four-finger tap: {detail}")


def set_all_gestures(enabled: bool) -> None:
    """Keep the raw swipe and tap reader in one master state."""
    previous_config = gestures_enabled()
    previous_tap = four_finger_tap_active()
    if enabled:
        set_gestures(True)
        try:
            set_four_finger_tap(True)
        except TouchpadError:
            if not previous_config:
                set_gestures(False)
            raise
        return

    set_four_finger_tap(False)
    try:
        set_gestures(False)
    except TouchpadError:
        if previous_tap:
            set_four_finger_tap(True)
        raise


def set_gestures(
    enabled: bool,
    *,
    config_path: Path | None = None,
    parent_config: Path | None = None,
    enabled_template: Path | None = None,
    disabled_template: Path | None = None,
    source_line: str | None = None,
    live: bool = True,
) -> None:
    if config_path is None:
        config_path, parent_config, enabled_template, disabled_template, source_line = gesture_runtime()
    else:
        parent_config = parent_config or PARENT_CONFIG
        enabled_template = enabled_template or ENABLED_TEMPLATE
        disabled_template = disabled_template or DISABLED_TEMPLATE
        source_line = source_line or SOURCE_LINE

    assert parent_config is not None
    assert enabled_template is not None
    assert disabled_template is not None
    assert source_line is not None
    template = enabled_template if enabled else disabled_template
    try:
        new_data = template.read_bytes()
    except OSError as error:
        raise TouchpadError(f"Touchpad template is missing: {template}") from error

    if live:
        try:
            parent_lines = parent_config.read_text(encoding="utf-8").splitlines()
        except OSError as error:
            raise TouchpadError(
                f"Hyprland gesture config is missing: {parent_config}"
            ) from error
        if source_line not in parent_lines:
            raise TouchpadError(
                "TOUCHPAD-GESTURES config is not sourced by Hyprland. Run the installer."
            )

    old_data = config_path.read_bytes() if config_path.exists() else None
    atomic_write(config_path, new_data)

    if not live:
        return

    reload_result = run_hyprctl("reload")
    errors_result = run_hyprctl("configerrors")
    errors = errors_result.stdout.strip()
    if reload_result.returncode == 0 and errors_result.returncode == 0 and not errors:
        return

    if old_data is None:
        config_path.unlink(missing_ok=True)
    else:
        atomic_write(config_path, old_data)
    try:
        subprocess.run(
            ["hyprctl", "reload"],
            check=False,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2,
        )
    except (OSError, subprocess.TimeoutExpired):
        pass
    detail = errors or reload_result.stdout.strip() or "Hyprland reload failed."
    raise TouchpadError(detail)


def status_payload() -> dict[str, object]:
    calibration = read_tap_calibration()
    return {
        "backend": "raw touchpad event reader",
        "state": "enabled"
        if gestures_enabled() and four_finger_tap_active()
        else "disabled",
        "gestures": {
            "three_finger_swipe_left": "forward",
            "three_finger_swipe_right": "back",
            "three_finger_swipe_up": "copy",
            "three_finger_swipe_down": "paste",
            "four_finger_stationary_tap": "enter",
        },
        "requirements": {"minimum_touch_contacts": 3},
        "four_finger_tap": {
            "max_tap_ms": calibration.max_tap_ms,
            "movement_percent": calibration.movement_percent,
        },
        "preserved": {"four_finger_horizontal": "workspace"},
    }


class Terminal:
    def __init__(self) -> None:
        self.fd = sys.stdin.fileno()
        self.original: list[int] | None = None
        self.buffer = bytearray()
        self.pet = dashboard_pet()

    def __enter__(self) -> "Terminal":
        if not sys.stdin.isatty() or not sys.stdout.isatty():
            raise TouchpadError("The interactive manager needs a terminal.")
        self.original = termios.tcgetattr(self.fd)
        tty.setraw(self.fd)
        self.write("\x1b[?1049h\x1b[?25l\x1b[?2004h")
        return self

    def __exit__(self, *_: object) -> None:
        if self.pet is not None:
            self.pet.clear()
        self.write(f"{RESET}\x1b[?2004l\x1b[?25h\x1b[?1049l")
        if self.original is not None:
            termios.tcsetattr(self.fd, termios.TCSADRAIN, self.original)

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
        size = shutil.get_terminal_size((90, 28))
        height, width = size.lines, size.columns
        if self.pet is not None:
            self.pet.clear()
        if branded:
            lines = dashboard_brand_page(lines)
        footer_start = next(
            (
                index
                for index in range(len(lines) - 1, -1, -1)
                if "Esc" in lines[index] or "←" in lines[index] or "<-" in lines[index]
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
                f"{DIM}{'─' * max(1, width)}{RESET}",
                *footer,
            ]
        self.write("\x1b[2J\x1b[H" + "\r\n".join(lines[:height]) + RESET)
        if branded and self.pet is not None:
            self.pet.show(pet_pose, height, width)

    def _read_more(self, timeout: float | None = None) -> bool:
        if timeout is not None:
            ready, _, _ = select.select([self.fd], [], [], timeout)
            if not ready:
                return False
        data = os.read(self.fd, 64)
        if not data:
            raise EOFError
        self.buffer.extend(data)
        return True

    def read_event(self) -> str:
        while not self.buffer:
            self._read_more()

        known = (
            (b"\x1b[A", "up"),
            (b"\x1b[B", "down"),
            (b"\x1b[C", "right"),
            (b"\x1b[D", "left"),
        )
        for sequence, event in known:
            if self.buffer.startswith(sequence):
                del self.buffer[: len(sequence)]
                return event

        byte = self.buffer[0]
        if byte == 0x1B:
            if len(self.buffer) == 1:
                self._read_more(0.04)
            for sequence, event in known:
                if self.buffer.startswith(sequence):
                    del self.buffer[: len(sequence)]
                    return event
            del self.buffer[0]
            return "escape"

        del self.buffer[0]
        if byte in (0x0D, 0x0A):
            return "enter"
        if byte == ord("?"):
            return "help"
        if byte == 0x03:
            raise ExitRequested
        return "other"


def show_help(terminal: Terminal) -> None:
    while True:
        width = shutil.get_terminal_size((90, 28)).columns
        terminal.draw(
            help_lines(
                [
                    ("↑ / ↓", "Gesture эсвэл тохируулга сонгоно"),
                    ("Enter / →", "Gesture-ийг асаах, унтраах эсвэл тохируулна"),
                    ("←", "Нүүр рүү буцна"),
                    ("Esc", "YESKO-оос гарна"),
                ],
                width,
            ),
            branded=True,
            pet_pose="question",
        )
        event = terminal.read_event()
        if event in {"help", "enter", "right", "left", "escape"}:
            return


def interactive() -> int:
    status = ""
    selected = 0
    with Terminal() as terminal:
        while True:
            active = gestures_enabled() and four_finger_tap_active()
            width = shutil.get_terminal_size((90, 28)).columns
            options = [
                MenuItem(
                    "Gesture-үүд",
                    "3-хурууны navigation, copy, paste",
                    secondary="Асаалттай" if active else "Унтраатай",
                ),
                MenuItem(
                    "4-хурууны Enter тохируулах",
                    "5 удаагийн товшилтоор босгыг тааруулна",
                ),
            ]
            detail_lines = menu_detail_lines(options, selected, width)
            lines = (
                page_header(
                    "TOUCHPAD-GESTURES",
                    path=("Нүүр", "Touchpad"),
                    helper="4-хурууны horizontal swipe нь workspace хэвээр үлдэнэ.",
                    width=width,
                )
                + menu_lines(options, selected, width)
                + [
                    "",
                f"  {DIM}     3-finger left         Forward{RESET}",
                f"  {DIM}     3-finger right        Back{RESET}",
                f"  {DIM}     3-finger up           Copy{RESET}",
                f"  {DIM}     3-finger down         Paste{RESET}",
                f"  {DIM}     4-finger stationary   Enter{RESET}",
                f"  {DIM}     4-finger horizontal   Workspace (preserved){RESET}",
                    *detail_lines,
                    nav_footer(action="Асаах / нээх"),
                ]
            )
            if status:
                lines.insert(-1, f"  {CYAN}{status}{RESET}")
            terminal.draw(
                lines,
                branded=True,
                pet_pose="sitting",
                above_divider_lines=len(detail_lines),
            )

            event = terminal.read_event()
            if event == "left":
                return 129
            if event == "escape":
                return 130
            if event == "help":
                show_help(terminal)
                continue
            if event == "up":
                selected = (selected - 1) % 2
                continue
            if event == "down":
                selected = (selected + 1) % 2
                continue
            if event not in {"enter", "right"}:
                continue

            if selected == 1:
                return 128

            try:
                set_all_gestures(not active)
            except TouchpadError as error:
                status = f"{RED}Could not update gestures: {error}{RESET}"
            else:
                status = f"Gestures {'enabled' if not active else 'disabled'}."


def wait_for_calibration_event(terminal: Terminal, lines: list[str]) -> None:
    terminal.draw(lines, branded=True, pet_pose="sitting")
    while True:
        event = terminal.read_event()
        if event in {"escape", "left"}:
            raise ExitRequested
        if event in {"enter", "right"}:
            return


def restore_tap_calibration(previous: bytes | None) -> None:
    if previous is None:
        FOUR_FINGER_CONFIG.unlink(missing_ok=True)
    else:
        atomic_write(FOUR_FINGER_CONFIG, previous)


def calibrate() -> int:
    """Calibrate only the on-demand four-finger Enter tap."""
    build_four_finger_reader()
    previous_config = (
        FOUR_FINGER_CONFIG.read_bytes() if FOUR_FINGER_CONFIG.exists() else None
    )
    was_active = four_finger_tap_active()
    paused = False
    configuration_written = False

    try:
        with Terminal() as terminal:
            wait_for_calibration_event(
                terminal,
                [
                    f"  {CYAN}{BOLD}TOUCHPAD-GESTURES ТОХИРУУЛГА{RESET}",
                    "",
                    f"  {DIM}Зөвхөн 4-хурууны хөдөлгөөнгүй товшилт -> Enter тохирно.{RESET}",
                    f"  {DIM}3-хурууны Forward, Back, Copy, Paste өөрчлөгдөхгүй.{RESET}",
                    "",
                    f"  {CYAN}Та {CALIBRATION_SAMPLES} удаа богино, хөдөлгөөнгүй товшилт хийнэ.{RESET}",
                    f"  {DIM}Хэмжих хугацаанд л Enter товшилт түр зогсоно.{RESET}",
                    "",
                    f"  {DIM}Enter/-> Эхлэх   <-/Esc Болих{RESET}",
                ],
            )

            if was_active:
                stop_four_finger_tap()
                paused = True

            samples: list[TapSample] = []
            for number in range(1, CALIBRATION_SAMPLES + 1):
                terminal.draw(
                    [
                        f"  {CYAN}{BOLD}TOUCHPAD-GESTURES ТОХИРУУЛГА{RESET}",
                        "",
                        f"  {CYAN}{BOLD}{number}/{CALIBRATION_SAMPLES} дахь товшилт{RESET}",
                        f"  {DIM}Яг 4 хуруугаа тавиад, богино хөдөлгөөнгүй товшилт хийнэ.{RESET}",
                        f"  {DIM}20 секунд хүлээнэ. Гарны товч бүү дар.{RESET}",
                        "",
                        f"  {DIM}3-хурууны gesture-үүд хэмжигдэхгүй, өөрчлөгдөхгүй.{RESET}",
                    ],
                    branded=True,
                    pet_pose="sitting",
                )
                samples.append(capture_tap_sample())
                if number < CALIBRATION_SAMPLES:
                    wait_for_calibration_event(
                        terminal,
                        [
                            f"  {CYAN}{BOLD}TOUCHPAD-GESTURES ТОХИРУУЛГА{RESET}",
                            "",
                            f"  {CYAN}{number}/{CALIBRATION_SAMPLES} хэмжигдлээ.{RESET}",
                            f"  {DIM}Үргэлжлүүлэхийн өмнө бүх хуруугаа бүрэн авна уу.{RESET}",
                            "",
                            f"  {DIM}Enter/-> Дараагийн товшилт   <-/Esc Болих{RESET}",
                        ],
                    )

            calibration = recommended_tap_calibration(samples)
            atomic_write(FOUR_FINGER_CONFIG, tap_calibration_data(calibration))
            configuration_written = True
            if paused:
                restart_four_finger_tap()
                paused = False

            terminal.draw(
                [
                    f"  {CYAN}{BOLD}TOUCHPAD-GESTURES ТОХИРУУЛГА{RESET}",
                    "",
                    f"  {CYAN}{BOLD}Хадгаллаа{RESET}",
                    f"  {DIM}4-хурууны товшилт: {calibration.max_tap_ms} ms хүртэл{RESET}",
                    f"  {DIM}Хөдөлгөөний хязгаар: тэнхлэг тус бүр {calibration.movement_percent:.1f}%{RESET}",
                    "",
                    f"  {DIM}3-хурууны Forward, Back, Copy, Paste өөрчлөгдөөгүй.{RESET}",
                    "",
                    f"  {DIM}Enter/-> Хаах   <-/Esc Хаах{RESET}",
                ],
                branded=True,
                pet_pose="celebrate",
            )
            while terminal.read_event() not in {"enter", "right", "left", "escape"}:
                pass
            return 0
    except BaseException as error:
        try:
            if configuration_written:
                restore_tap_calibration(previous_config)
            if paused:
                restart_four_finger_tap()
        except TouchpadError as recovery_error:
            raise TouchpadError(
                f"Calibration stopped and recovery failed: {recovery_error}"
            ) from error
        raise


def self_test() -> None:
    with tempfile.TemporaryDirectory(prefix="touchpad-self-test.") as directory:
        root = Path(directory)
        enabled_template = root / "enabled.conf"
        disabled_template = root / "disabled.conf"
        config_path = root / "touchpad.conf"
        enabled_template.write_text("# enabled\n", encoding="utf-8")
        disabled_template.write_text("# disabled\n", encoding="utf-8")
        set_gestures(
            True,
            config_path=config_path,
            enabled_template=enabled_template,
            disabled_template=disabled_template,
            live=False,
        )
        assert gestures_enabled(config_path, enabled_template)
        set_gestures(
            False,
            config_path=config_path,
            enabled_template=enabled_template,
            disabled_template=disabled_template,
            live=False,
        )
        assert not gestures_enabled(config_path, enabled_template)
        assert LUA_CONFIG.name == "touchpad-gestures.lua"
        assert LUA_SOURCE_LINE.startswith('dofile("')
        calibration = recommended_tap_calibration(
            [
                TapSample(170, 4, 6, 1000, 1000),
                TapSample(180, 6, 2, 1000, 1000),
                TapSample(175, 5, 3, 1000, 1000),
                TapSample(165, 4, 4, 1000, 1000),
                TapSample(185, 7, 1, 1000, 1000),
            ]
        )
        assert calibration == TapCalibration(285, 1.2)
        tap_config = root / "four-finger-tap.conf"
        atomic_write(tap_config, tap_calibration_data(calibration))
        assert read_tap_calibration(tap_config) == calibration
        assert parse_tap_sample(
            "tap_ms=180 movement_x=7 movement_y=1 range_x=1000 range_y=1000\n"
        ) == TapSample(180, 7, 1, 1000, 1000)
    assert FOUR_FINGER_SERVICE.endswith(".service")
    print("PASS: TOUCHPAD-GESTURES self-test")


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description="Manage native touchpad gestures.")
    parser.add_argument(
        "command",
        nargs="?",
        choices=("calibrate",),
        help="measure five four-finger taps and tune only the Enter tap",
    )
    parser.add_argument("--list", action="store_true", help="print gesture settings")
    state = parser.add_mutually_exclusive_group()
    state.add_argument("--enable", action="store_true", help="enable gestures")
    state.add_argument("--disable", action="store_true", help="disable gestures")
    parser.add_argument("--self-test", action="store_true", help=argparse.SUPPRESS)
    return parser.parse_args()


def main() -> int:
    args = parse_args()
    if args.self_test:
        self_test()
        return 0
    if args.list:
        print(json.dumps(status_payload(), indent=2, ensure_ascii=False))
        return 0
    if args.enable or args.disable:
        try:
            set_all_gestures(args.enable)
        except TouchpadError as error:
            print(f"tpg: {error}", file=sys.stderr)
            return 1
        print(f"Touchpad gestures {'enabled' if args.enable else 'disabled'}.")
        return 0

    old_handlers = {
        signum: signal.getsignal(signum)
        for signum in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
    }

    def stop_cleanly(_signum: int, _frame: object) -> None:
        raise KeyboardInterrupt

    for signum in old_handlers:
        signal.signal(signum, stop_cleanly)
    try:
        if args.command == "calibrate":
            return calibrate()
        result = interactive()
        return calibrate() if result == 128 else result
    except (KeyboardInterrupt, ExitRequested):
        return 130
    except (TouchpadError, EOFError) as error:
        print(f"tpg: {error}", file=sys.stderr)
        return 1
    finally:
        for signum, handler in old_handlers.items():
            signal.signal(signum, handler)


if __name__ == "__main__":
    raise SystemExit(main())
