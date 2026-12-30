"""Shared terminal image helpers for Dashboard-owned terminal screens."""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

try:
    from .paths import PROJECT_ROOT
except ImportError:
    from paths import PROJECT_ROOT  # type: ignore[no-redef]

CSI = "\x1b["
RESET = f"{CSI}0m"

YESKO_LOGO = (
    f"{CSI}1;38;5;51m██╗   ██╗███████╗███████╗██╗  ██╗ ██████╗{RESET}",
    f"{CSI}1;38;5;45m╚██╗ ██╔╝██╔════╝██╔════╝██║ ██╔╝██╔═══██╗{RESET}",
    f"{CSI}1;38;5;39m ╚████╔╝ █████╗  ███████╗█████╔╝ ██║   ██║{RESET}",
    f"{CSI}1;38;5;33m  ╚██╔╝  ██╔══╝  ╚════██║██╔═██╗ ██║   ██║{RESET}",
    f"{CSI}1;38;5;27m   ██║   ███████╗███████║██║  ██╗╚██████╔╝{RESET}",
    f"{CSI}1;38;5;21m   ╚═╝   ╚══════╝╚══════╝╚═╝  ╚═╝ ╚═════╝{RESET}",
)

PET_ROOT = PROJECT_ROOT / "assets" / "pet"
PET_POSE_NAMES = (
    "idle",
    "shy",
    "sitting",
    "wave",
    "side",
    "celebrate",
    "cry",
    "heart",
    "question",
    "sleep",
)
PET_POSES = {
    name: PET_ROOT / "poses" / f"{name}.png"
    for name in PET_POSE_NAMES
}
PET_MENU_POSES = tuple(
    PET_POSES[name]
    for name in (
        "idle",
        "shy",
        "sitting",
        "wave",
        "celebrate",
        "side",
        "question",
        "cry",
        "sleep",
        "heart",
    )
)

PET_IMAGE_ID = 9137001
PET_COLUMNS = 18
PET_ROWS = 8
PET_LEFT = 47
PET_TOP = 1
PET_PLACE = f"{PET_COLUMNS}x{PET_ROWS}@{PET_LEFT}x{PET_TOP}"


def dashboard_brand_enabled() -> bool:
    return os.environ.get("TERMINAL_DASHBOARD") == "1"


def render_brand() -> list[str]:
    """Legacy layout hook; the text logo was removed from CLI screens."""
    return []


def branded_page(lines: list[str]) -> list[str]:
    return ["", *lines]


def kitty_pet_command(
    image_path: Path,
    *,
    image_id: int = PET_IMAGE_ID,
) -> list[str]:
    return [
        "kitten",
        "icat",
        "--stdin=no",
        "--transfer-mode=file",
        "--scale-up=yes",
        "--align=center",
        "--image-id",
        str(image_id),
        "--place",
        PET_PLACE,
        str(image_path),
    ]


class KittyPet:
    def __init__(self) -> None:
        self.visible = False
        first_id = PET_IMAGE_ID + (os.getpid() % 10_000) * 100_000
        self.image_id: int | None = None
        self.next_image_id = first_id

    @staticmethod
    def supported(height: int, width: int, image_path: Path) -> bool:
        is_kitty = "KITTY_WINDOW_ID" in os.environ or "kitty" in os.environ.get(
            "TERM", ""
        )
        return (
            os.environ.get("YESKO_PET_DISABLE") != "1"
            and is_kitty
            and shutil.which("kitten") is not None
            and image_path.is_file()
            and height >= 23
            and width >= PET_LEFT + PET_COLUMNS + 1
        )

    @staticmethod
    def _write(text: str) -> None:
        sys.stdout.write(text)
        sys.stdout.flush()

    def clear(self) -> None:
        if not self.visible or self.image_id is None:
            return

        self._write(f"\x1b_Ga=d,d=I,i={self.image_id},q=2\x1b\\")
        self.visible = False
        self.image_id = None

    def show_path(self, image_path: Path, height: int, width: int) -> None:
        if not self.supported(height, width, image_path):
            return

        image_id = self.next_image_id
        self.next_image_id += 1

        try:
            result = subprocess.run(
                kitty_pet_command(image_path, image_id=image_id),
                check=False,
                stderr=subprocess.DEVNULL,
                timeout=2,
            )
        except (OSError, subprocess.TimeoutExpired):
            return

        self.visible = result.returncode == 0
        self.image_id = image_id if self.visible else None
        self._write("\x1b[H")

    def show(self, pose: str, height: int, width: int) -> None:
        self.show_path(PET_POSES[pose], height, width)
