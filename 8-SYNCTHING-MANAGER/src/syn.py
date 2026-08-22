#!/usr/bin/env python3
"""Friendly, keyboard-first Syncthing manager for TERMINAL-DASHBOARD."""

from __future__ import annotations

import json
import os
import subprocess
import sys
import time
import xml.etree.ElementTree as ET
from dataclasses import dataclass, field
from pathlib import Path
from urllib.error import HTTPError, URLError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

from yesko_dashboard.branding import PET_POSES, branded_page
from yesko_dashboard.dashboard import (
    BOLD,
    CYAN,
    DIM,
    GREEN,
    RED,
    RESET,
    YELLOW,
    DashboardError,
    ExitRequested,
    Terminal,
)


GUI_URL = "http://127.0.0.1:8384"
SERVICE = "syncthing.service"
CONFIG_PATH = Path(
    os.environ.get("STCONFDIR", Path.home() / ".local" / "state" / "syncthing")
) / "config.xml"


@dataclass(frozen=True)
class Folder:
    folder_id: str
    label: str
    path: str
    mode: str
    paused: bool
    watcher_enabled: bool
    rescan_interval: int
    device_ids: tuple[str, ...]


@dataclass(frozen=True)
class Device:
    device_id: str
    name: str
    paused: bool
    connected: bool
    address: str = ""


@dataclass
class Snapshot:
    service: str
    folders: list[Folder] = field(default_factory=list)
    devices: list[Device] = field(default_factory=list)
    errors: list[str] = field(default_factory=list)
    warning: str = ""
    collected_at: float = field(default_factory=time.time)


class CliError(RuntimeError):
    pass


def cli(*arguments: str, timeout: float = 12) -> str:
    """Run Syncthing's official CLI without ever exposing API credentials."""
    try:
        result = subprocess.run(
            ["syncthing", "cli", *arguments],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
            timeout=timeout,
        )
    except FileNotFoundError as error:
        raise CliError("syncthing is not installed or not in PATH") from error
    except subprocess.TimeoutExpired as error:
        raise CliError("Syncthing did not answer within 12 seconds") from error
    if result.returncode:
        detail = result.stderr.strip() or result.stdout.strip() or "unknown CLI error"
        raise CliError(detail)
    return result.stdout


def cli_json(*arguments: str) -> object:
    try:
        return json.loads(cli(*arguments))
    except json.JSONDecodeError as error:
        raise CliError(f"Syncthing returned invalid JSON: {error}") from error


def rest_json(
    endpoint: str,
    *,
    method: str = "GET",
    query: dict[str, str] | None = None,
    payload: object | None = None,
) -> object:
    """Use the local REST API for actions not exposed by the official CLI.

    The API key remains in the private Syncthing config and is never displayed
    in a command line, log, screen, or error message.
    """
    try:
        gui = ET.parse(CONFIG_PATH).getroot().find("gui")
        api_key = gui.findtext("apikey", "") if gui is not None else ""
    except (OSError, ET.ParseError) as error:
        raise CliError("Could not read the local Syncthing GUI configuration") from error
    if not api_key:
        raise CliError("The local Syncthing GUI API key is unavailable")

    url = f"{GUI_URL}/rest/{endpoint.lstrip('/')}"
    if query:
        url += "?" + urlencode(query)
    data = json.dumps(payload).encode("utf-8") if payload is not None else None
    request = Request(
        url,
        data=data,
        method=method,
        headers={"X-API-Key": api_key, "Content-Type": "application/json"},
    )
    try:
        with urlopen(request, timeout=12) as response:
            body = response.read().decode("utf-8")
    except HTTPError as error:
        raise CliError(f"Syncthing API returned HTTP {error.code}") from error
    except (URLError, OSError) as error:
        raise CliError("The local Syncthing API is unavailable") from error
    if not body.strip():
        return None
    try:
        return json.loads(body)
    except json.JSONDecodeError:
        return body


def service_state() -> str:
    try:
        result = subprocess.run(
            ["systemctl", "--user", "is-active", SERVICE],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
            text=True,
            timeout=5,
        )
    except (FileNotFoundError, subprocess.TimeoutExpired):
        return "unknown"
    return result.stdout.strip() or "inactive"


def local_config() -> tuple[list[Folder], list[Device]]:
    """Read enough local config to remain useful while the service is stopped."""
    try:
        root = ET.parse(CONFIG_PATH).getroot()
    except (OSError, ET.ParseError):
        return [], []
    folders: list[Folder] = []
    for element in root.findall("folder"):
        folder_id = element.get("id", "")
        if not folder_id:
            continue
        folders.append(
            Folder(
                folder_id=folder_id,
                label=element.get("label", folder_id),
                path=element.get("path", ""),
                mode=element.get("type", "sendreceive"),
                paused=(element.findtext("paused", "false") == "true"),
                watcher_enabled=(element.get("fsWatcherEnabled", "false") == "true"),
                rescan_interval=int(element.get("rescanIntervalS", "3600")),
                device_ids=tuple(
                    child.get("id", "") for child in element.findall("device") if child.get("id")
                ),
            )
        )
    devices: list[Device] = []
    for element in root.findall("device"):
        device_id = element.get("id", "")
        if device_id:
            devices.append(
                Device(
                    device_id=device_id,
                    name=element.get("name", device_id),
                    paused=(element.findtext("paused", "false") == "true"),
                    connected=False,
                )
            )
    return folders, devices


def one_line(text: str, limit: int = 110) -> str:
    text = " ".join(text.split())
    return text if len(text) <= limit else text[: limit - 3] + "..."


def mode_label(mode: str) -> str:
    return {
        "sendreceive": "хоёр тал руу",
        "sendonly": "зөвхөн эндээс явна",
        "receiveonly": "зөвхөн энд ирнэ",
    }.get(mode, mode or "тодорхойгүй")


def friendly_folder_id(label: str, existing_ids: set[str]) -> str:
    """Make the technical folder ID automatically from a human name."""
    cleaned = "".join(
        character.lower() if character.isascii() and character.isalnum() else "-"
        for character in label
    ).strip("-")
    base = cleaned or "folder"
    candidate = base
    number = 2
    while candidate in existing_ids:
        candidate = f"{base}-{number}"
        number += 1
    return candidate


def collect_snapshot() -> Snapshot:
    state = service_state()
    fallback_folders, fallback_devices = local_config()
    snapshot = Snapshot(service=state, folders=fallback_folders, devices=fallback_devices)
    if state != "active":
        snapshot.warning = "Service is stopped; folder data is from local config."
        return snapshot
    try:
        system = cli_json("show", "system")
        self_id = system.get("myID", "") if isinstance(system, dict) else ""
        connections_data = cli_json("show", "connections")
        connections = connections_data.get("connections", {}) if isinstance(connections_data, dict) else {}
        folders: list[Folder] = []
        for folder_id in cli("config", "folders", "list").splitlines():
            if not folder_id:
                continue
            data = cli_json("config", "folders", folder_id, "dump-json")
            if isinstance(data, dict):
                folders.append(
                    Folder(
                        folder_id=str(data.get("id", folder_id)),
                        label=str(data.get("label", folder_id)),
                        path=str(data.get("path", "")),
                        mode=str(data.get("type", "sendreceive")),
                        paused=bool(data.get("paused", False)),
                        watcher_enabled=bool(data.get("fsWatcherEnabled", False)),
                        rescan_interval=int(data.get("rescanIntervalS", 3600)),
                        device_ids=tuple(
                            str(device.get("deviceID", ""))
                            for device in data.get("devices", [])
                            if isinstance(device, dict) and device.get("deviceID")
                        ),
                    )
                )
        devices: list[Device] = []
        for device_id in cli("config", "devices", "list").splitlines():
            if not device_id or device_id == self_id:
                continue
            data = cli_json("config", "devices", device_id, "dump-json")
            if not isinstance(data, dict):
                continue
            connection = connections.get(device_id, {})
            if not isinstance(connection, dict):
                connection = {}
            devices.append(
                Device(
                    device_id=device_id,
                    name=str(data.get("name", device_id)),
                    paused=bool(data.get("paused", False)),
                    connected=bool(connection.get("connected", False)),
                    address=str(connection.get("address", "")),
                )
            )
        errors_data = cli_json("errors", "show")
        if isinstance(errors_data, dict) and isinstance(errors_data.get("errors"), list):
            snapshot.errors = [str(error) for error in errors_data["errors"]]
        snapshot.folders = folders
        snapshot.devices = devices
    except CliError as error:
        snapshot.warning = f"Live data unavailable: {one_line(str(error))}"
    return snapshot


class SyncthingManager:
    def __init__(self, terminal: Terminal) -> None:
        self.terminal = terminal
        self.snapshot = collect_snapshot()

    def refresh(self) -> None:
        self.snapshot = collect_snapshot()

    def draw(self, lines: list[str], pose: str = "sitting") -> None:
        self.terminal.draw(branded_page(lines), pet_path=PET_POSES[pose])

    def wait_back(self) -> None:
        while True:
            event, _ = self.terminal.read_event()
            if event in {"enter", "left", "right", "text"}:
                return

    def message(self, title: str, body: list[str], pose: str = "question") -> None:
        self.draw(
            [
                f"  {CYAN}{BOLD}{title}{RESET}",
                "",
                *(f"  {line}" for line in body),
                "",
                f"  {DIM}Enter эсвэл ← Буцах{RESET}",
            ],
            pose,
        )
        self.wait_back()

    def confirm(self, title: str, question: str) -> bool:
        selected = 0
        while True:
            options = ("Үгүй, буцъя", "Тийм, үргэлжлүүлье")
            lines = [f"  {YELLOW}{BOLD}{title}{RESET}", "", f"  {question}", ""]
            for index, label in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(f"  {style}{marker} {label}{RESET}")
            lines.extend(["", f"  {DIM}↑/↓ Сонго   Enter Батал   ← Буцах{RESET}"])
            self.draw(lines, "question")
            event, _ = self.terminal.read_event()
            if event in {"up", "down"}:
                selected = 1 - selected
            elif event == "enter":
                return selected == 1
            elif event == "left":
                return False

    def prompt_fields(
        self,
        title: str,
        fields: tuple[tuple[str, str, str, bool], ...],
    ) -> dict[str, str] | None:
        """Collect a small form in cooked mode, then restore the TUI safely."""
        values: dict[str, str] = {}
        try:
            with self.terminal.cooked():
                print()
                print(f"{title}  (болих бол Ctrl+C дар)")
                print()
                for key, label, default, required in fields:
                    suffix = f" [{default}]" if default else ""
                    value = input(f"  {label}{suffix}: ").strip()
                    if not value:
                        value = default
                    if required and not value:
                        print("\nБолилоо: энэ мөрийг заавал бөглөнө.")
                        input("syn рүү буцахын тулд Enter дар...")
                        return None
                    values[key] = value
        except (EOFError, KeyboardInterrupt):
            return None
        return values

    def typed_confirmation(self, title: str, warning: str, token: str) -> bool:
        if not self.confirm(title, warning):
            return False
        answer = self.prompt_fields(
            title,
            (("token", f"Type exactly: {token}", "", True),),
        )
        return answer is not None and answer["token"] == token

    def paged(self, title: str, body: list[str], pose: str = "question") -> None:
        offset = 0
        while True:
            height, _ = self.terminal.size()
            page_size = max(4, height - 16)
            offset = min(offset, max(0, len(body) - page_size))
            page = body[offset : offset + page_size]
            lines = [f"  {CYAN}{BOLD}{title}{RESET}", "", *(f"  {line}" for line in page)]
            lines.extend(
                [
                    "",
                    f"  {DIM}{offset + 1}-{min(len(body), offset + page_size)} of {len(body)}"
                    "   ↑/↓ Scroll   ← Back{RESET}",
                ]
            )
            self.draw(lines, pose)
            event, _ = self.terminal.read_event()
            if event == "up":
                offset = max(0, offset - 1)
            elif event == "down":
                offset = min(max(0, len(body) - page_size), offset + 1)
            elif event == "left":
                return

    def main_menu(self) -> None:
        selected = 0
        options = (
            ("1", "МИНИЙ ХАВТАС", "Юу sync хийж байгааг харна, нэмнэ, засна"),
            ("2", "МИНИЙ ТӨХӨӨРӨМЖ", "Утас, компьютерээ холбоно"),
            ("3", "SYNC-ИЙН ТӨЛӨВ", "Одоо юу болж байгааг энгийнээр харна"),
            ("4", "ТУСЛАМЖ / АСУУДАЛ", "Алдаа болон сүүлийн мэдээллийг харна"),
            ("5", "НАРИЙН ТОХИРГОО", "Service, invitation, log зэрэг"),
            ("6", "WEB ХУУДСЫГ НЭЭХ", "Browser дээрх бүтэн Syncthing"),
            ("7", "ДЭЭРЭЭС НЬ ШАЛГАХ", "Одоогийн төлвийг дахин уншина"),
        )
        while True:
            service_color = GREEN if self.snapshot.service == "active" else YELLOW
            device_count = sum(device.connected for device in self.snapshot.devices)
            lines = [
                f"  {CYAN}{BOLD}SYNCTHING-MANAGER{RESET}",
                "",
                f"  {DIM}Компьютер ба утсан дээрх файлуудыг ижил байлгана.{RESET}",
                "",
                f"  Sync      {service_color}{'АСААЛТТАЙ' if self.snapshot.service == 'active' else 'УНТРААТАЙ'}{RESET}"
                f"    Хавтас  {len(self.snapshot.folders)}"
                f"    Холбогдсон төхөөрөмж  {device_count}/{len(self.snapshot.devices)}",
                "",
            ]
            for index, (number, label, description) in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(f"  {style}{marker} {number}  {label:<16} {description}{RESET}")
            if self.snapshot.warning:
                lines.extend(["", f"  {YELLOW}Info: {one_line(self.snapshot.warning, 95)}{RESET}"])
            lines.extend(["", f"  {DIM}↑/↓ Сонго   Enter Нээ   R Дахин шалга   Esc Гарах{RESET}"])
            self.draw(lines, "sitting")
            event, value = self.terminal.read_event()
            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value.lower() == "r":
                self.refresh()
            elif event == "text" and value in {str(index) for index in range(1, 8)}:
                selected = int(value) - 1
                self.open_option(selected)
            elif event in {"enter", "right"}:
                self.open_option(selected)

    def open_option(self, selected: int) -> None:
        if selected == 0:
            self.folders_menu()
        elif selected == 1:
            self.devices_menu()
        elif selected == 2:
            self.overview()
        elif selected == 3:
            self.error_view()
        elif selected == 4:
            self.advanced_menu()
        elif selected == 5:
            self.open_web_gui()
        elif selected == 6:
            self.refresh()

    def advanced_menu(self) -> None:
        selected = 0
        options = (
            ("Sync асаах / унтраах / restart", self.service_menu),
            ("Шинэ invitation-ууд", self.pending_view),
            ("Алдаа, log, error clear", self.error_view),
        )
        while True:
            lines = [
                f"  {CYAN}{BOLD}НАРИЙН ТОХИРГОО{RESET}",
                "",
                f"  {DIM}Эндхийн зүйлсийг зөвхөн хэрэгтэй үедээ өөрчилнө.{RESET}",
                "",
            ]
            for index, (label, _action) in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(f"  {style}{marker} {index + 1}  {label}{RESET}")
            lines.extend(["", f"  {DIM}↑/↓ Сонго   Enter Нээ   ← Буцах{RESET}"])
            self.draw(lines, "question")
            event, value = self.terminal.read_event()
            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "left":
                return
            elif event in {"enter", "right"} or (event == "text" and value in {"1", "2", "3"}):
                if event == "text":
                    selected = int(value) - 1
                options[selected][1]()

    def overview(self) -> None:
        connected = sum(device.connected for device in self.snapshot.devices)
        paused = sum(folder.paused for folder in self.snapshot.folders)
        body = [
            f"Sync: {'АСААЛТТАЙ' if self.snapshot.service == 'active' else 'УНТРААТАЙ'}",
            f"Хавтас: {len(self.snapshot.folders)} нийт · {paused} түр зогссон",
            f"Төхөөрөмж: {connected}/{len(self.snapshot.devices)} холбогдсон",
            f"Асуудал: {len(self.snapshot.errors)}",
            "",
            "Энд бүх зүйл бэлэн бол файлууд чинь өөрөө ижил болно.",
        ]
        for folder in self.snapshot.folders:
            state = "ТҮР ЗОГССОН" if folder.paused else "БЭЛЭН"
            body.append(f"· {folder.label} [{state}]")
        if self.snapshot.warning:
            body.append(f"{YELLOW}{one_line(self.snapshot.warning)}{RESET}")
        self.message("SYNC-ИЙН ТӨЛӨВ", body, "side")

    def folders_menu(self) -> None:
        selected = 0
        while True:
            lines = [
                f"  {CYAN}{BOLD}МИНИЙ ХАВТАСНУУД{RESET}",
                "",
                f"  {DIM}Эдгээр хавтасны файл компьютер, утсан дээр ижил байна.{RESET}",
                "",
            ]
            if self.snapshot.folders:
                for index, folder in enumerate(self.snapshot.folders):
                    marker = ">" if index == selected else " "
                    style = f"{CYAN}{BOLD}" if index == selected else DIM
                    state = f"{YELLOW}ТҮР ЗОГССОН{RESET}" if folder.paused else f"{GREEN}БЭЛЭН{RESET}"
                    lines.append(f"  {style}{marker} {folder.label:<20} {state}  {mode_label(folder.mode)}{RESET}")
                    lines.append(f"  {DIM}    {folder.path}{RESET}")
            else:
                lines.append(f"  {DIM}Одоогоор нэг ч хавтас байхгүй байна.{RESET}")
            lines.extend(
                [
                    "",
                    f"  {CYAN}{BOLD}A{RESET}  Шинэ хавтас нэмэх",
                    f"  {DIM}↑/↓ Сонго   Enter Нээ   A Нэм   ← Буцах   R Шалга{RESET}",
                ]
            )
            self.draw(lines, "wave")
            event, value = self.terminal.read_event()
            if event == "up" and self.snapshot.folders:
                selected = (selected - 1) % len(self.snapshot.folders)
            elif event == "down" and self.snapshot.folders:
                selected = (selected + 1) % len(self.snapshot.folders)
            elif event == "left":
                return
            elif event == "text" and value.lower() == "r":
                self.refresh()
                if self.snapshot.folders:
                    selected = min(selected, len(self.snapshot.folders) - 1)
            elif event == "text" and value.lower() == "a":
                self.add_folder()
                self.refresh()
                if self.snapshot.folders:
                    selected = min(selected, len(self.snapshot.folders) - 1)
            elif event in {"enter", "right"} and self.snapshot.folders:
                self.folder_detail(self.snapshot.folders[selected])

    def add_folder(self) -> None:
        if self.snapshot.service != "active":
            self.message("SERVICE REQUIRED", ["Start Syncthing before adding a folder."], "question")
            return
        devices_hint = ", ".join(
            f"{index + 1}={device.name}" for index, device in enumerate(self.snapshot.devices)
        ) or "одоогоор төхөөрөмж нэмээгүй"
        values = self.prompt_fields(
            "ШИНЭ ХАВТАС НЭМЭХ",
            (
                ("label", "Хавтасны нэр (ж: Зураг)", "", True),
                ("path", "Хавтасны зам (ж: /mnt/work/Зураг)", "", True),
                ("devices", f"Хэнтэй хамт sync хийх вэ? Дугаар(ууд): {devices_hint}", "", False),
            ),
        )
        if values is None:
            return
        folder_id = friendly_folder_id(values["label"], {folder.folder_id for folder in self.snapshot.folders})
        if not Path(values["path"]).is_absolute():
            self.message("ЗАМ БУРУУ", ["/ -ээр эхэлсэн бүтэн зам бичээрэй. Ж: /mnt/work/Зураг"], "cry")
            return
        if not self.confirm(
            "ХАВТАС НЭМЭХ",
            f"'{values['label']}' хавтсыг sync-д оруулах уу? Доторх файл бусад сонгосон төхөөрөмжид очно.",
        ):
            return
        try:
            cli(
                "config", "folders", "add",
                "--id", folder_id,
                "--label", values["label"],
                "--path", values["path"],
                "--type", "sendreceive",
            )
            selected_numbers = [item.strip() for item in values["devices"].split(",") if item.strip()]
            for number in selected_numbers:
                if not number.isdigit() or not 1 <= int(number) <= len(self.snapshot.devices):
                    raise CliError(f"Төхөөрөмжийн дугаар буруу: {number}")
                device_id = self.snapshot.devices[int(number) - 1].device_id
                cli("config", "folders", folder_id, "devices", "add", "--device-id", device_id)
        except CliError as error:
            self.message("НЭМЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
            return
        self.message("БОЛЛОО", [f"{values['label']} одоо sync-д орлоо.", "Дараа нь хаана sync хийхээ өөрчилж болно."], "celebrate")

    def folder_detail(self, folder: Folder) -> None:
        while True:
            live_folder = next((item for item in self.snapshot.folders if item.folder_id == folder.folder_id), folder)
            state = f"{YELLOW}PAUSED{RESET}" if live_folder.paused else f"{GREEN}ACTIVE{RESET}"
            action = "Sync-ийг үргэлжлүүлэх" if live_folder.paused else "Sync-ийг түр зогсоох"
            runtime = self.folder_runtime(live_folder)
            lines = [
                f"  {CYAN}{BOLD}{live_folder.label}{RESET}", "",
                f"  Төлөв          {state}",
                f"  Байршил        {live_folder.path}",
                f"  Sync төрөл     {mode_label(live_folder.mode)}",
                f"  Хуваалцсан     {max(0, len(live_folder.device_ids) - 1)} төхөөрөмж",
                *runtime,
                "",
                f"  {CYAN}{BOLD}P{RESET}  {action}",
                f"  {CYAN}{BOLD}S{RESET}  Аль төхөөрөмжтэй хуваалцах вэ?",
                f"  {CYAN}{BOLD}R{RESET}  Одоо шалгаад sync хийх",
                f"  {CYAN}{BOLD}E{RESET}  Нэр эсвэл байршил солих",
                f"  {CYAN}{BOLD}I{RESET}  Sync хийхгүй зүйл сонгох",
                f"  {CYAN}{BOLD}V{RESET}  Хуучин хувилбар хадгалах",
                f"  {CYAN}{BOLD}O{RESET}  Нарийн / аюултай үйлдэл",
                f"  {RED}{BOLD}D{RESET}  Энэ хавтсыг sync-ээс гаргах", "",
                f"  {DIM}F Дахин шалгах   ← Буцах{RESET}",
            ]
            self.draw(lines, "celebrate" if not live_folder.paused else "sleep")
            event, value = self.terminal.read_event()
            if event == "left":
                return
            if event == "text" and value.lower() == "f":
                self.refresh()
            elif event == "text" and value.lower() == "p":
                self.toggle_folder(live_folder)
                self.refresh()
            elif event == "text" and value.lower() == "e":
                self.edit_folder(live_folder)
                self.refresh()
            elif event == "text" and value.lower() == "s":
                self.folder_shares(live_folder)
                self.refresh()
            elif event == "text" and value.lower() == "i":
                self.ignore_rules(live_folder)
            elif event == "text" and value.lower() == "v":
                self.configure_versioning(live_folder)
                self.refresh()
            elif event == "text" and value.lower() == "r":
                self.scan_folder(live_folder)
            elif event == "text" and value.lower() == "o":
                self.override_folder(live_folder)
            elif event == "text" and value.lower() == "d":
                if self.delete_folder(live_folder):
                    self.refresh()
                    return

    def folder_runtime(self, folder: Folder) -> list[str]:
        if self.snapshot.service != "active" or folder.paused:
            return []
        try:
            completion = rest_json("db/completion", query={"folder": folder.folder_id})
            status = rest_json("db/status", query={"folder": folder.folder_id})
        except CliError:
            return []
        lines: list[str] = []
        if isinstance(completion, dict) and "completion" in completion:
            lines.append(f"  Бэлэн байдал   {completion.get('completion', '?')}%")
        if isinstance(status, dict) and status.get("state"):
            state = "Бэлэн" if status.get("state") == "idle" else str(status.get("state"))
            lines.append(f"  Одоо           {state}")
        return lines

    def edit_folder(self, folder: Folder) -> None:
        if self.snapshot.service != "active":
            self.message("ЭХЛЭЭД SYNC-ИЙГ АСАА", ["Хавтас засахын өмнө Sync асаалттай байх хэрэгтэй."], "question")
            return
        values = self.prompt_fields(
            "ХАВТАС ЗАСАХ",
            (
                ("label", "Харагдах нэр", folder.label, True),
                ("path", "Хавтасны зам", folder.path, True),
                ("mode", "Sync төрөл: sendreceive / sendonly / receiveonly", folder.mode, True),
                ("rescan", "Автоматаар шалгах секунд (0 = унтраах)", str(folder.rescan_interval), True),
            ),
        )
        if values is None:
            return
        if values["mode"] not in {"sendreceive", "sendonly", "receiveonly"}:
            self.message("SYNC ТӨРӨЛ БУРУУ", ["sendreceive, sendonly эсвэл receiveonly гэж бичнэ."], "cry")
            return
        if not Path(values["path"]).is_absolute() or not values["rescan"].isdigit():
            self.message("ТОХИРГОО БУРУУ", ["Зам /-ээр эхэлж, секунд нь бүхэл тоо байх ёстой."], "cry")
            return
        if not self.confirm("ХАВТАС ЗАСАХ", f"'{folder.label}'-ийн шинэ тохиргоог хадгалах уу?"):
            return
        try:
            cli("config", "folders", folder.folder_id, "label", "set", values["label"])
            cli("config", "folders", folder.folder_id, "path", "set", values["path"])
            cli("config", "folders", folder.folder_id, "type", "set", values["mode"])
            cli("config", "folders", folder.folder_id, "rescan-intervals", "set", values["rescan"])
        except CliError as error:
            self.message("ХАДГАЛЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
            return
        self.message("БОЛЛОО", ["Хавтасны тохиргоо хадгалагдлаа."], "wave")

    def folder_shares(self, folder: Folder) -> None:
        if self.snapshot.service != "active":
            self.message("ЭХЛЭЭД SYNC-ИЙГ АСАА", ["Хэнтэй хуваалцахаа өөрчлөхийн өмнө Sync асаана."], "question")
            return
        if not self.snapshot.devices:
            self.message("ЭХЛЭЭД ТӨХӨӨРӨМЖ НЭМ", ["Утас эсвэл өөр компьютер нэмсний дараа хавтас хуваалцана."], "question")
            return
        selected = 0
        while True:
            live_folder = next((item for item in self.snapshot.folders if item.folder_id == folder.folder_id), folder)
            lines = [f"  {CYAN}{BOLD}ХЭНТЭЙ ХУВААЛЦАХ ВЭ? · {live_folder.label}{RESET}", ""]
            for index, device in enumerate(self.snapshot.devices):
                shared = device.device_id in live_folder.device_ids
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                state = f"{GREEN}ХУВААЛЦСАН{RESET}" if shared else f"{DIM}ХУВААЛЦААГҮЙ{RESET}"
                lines.append(f"  {style}{marker} {device.name:<24} {state}{RESET}")
            lines.extend(["", f"  {DIM}↑/↓ Сонго   Enter Нэмэх/авах   ← Буцах{RESET}"])
            self.draw(lines, "heart")
            event, _ = self.terminal.read_event()
            if event == "up":
                selected = (selected - 1) % len(self.snapshot.devices)
            elif event == "down":
                selected = (selected + 1) % len(self.snapshot.devices)
            elif event == "left":
                return
            elif event in {"enter", "right"}:
                device = self.snapshot.devices[selected]
                shared = device.device_id in live_folder.device_ids
                verb = "хуваалцахаа болих" if shared else "хуваалцах"
                if not self.confirm("ХАВТАС ХУВААЛЦАХ", f"'{live_folder.label}' хавтсыг {device.name}-тай {verb} уу?"):
                    continue
                try:
                    if shared:
                        cli("config", "folders", live_folder.folder_id, "devices", device.device_id, "delete")
                    else:
                        cli("config", "folders", live_folder.folder_id, "devices", "add", "--device-id", device.device_id)
                except CliError as error:
                    self.message("ӨӨРЧИЛЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
                else:
                    self.refresh()
                    self.message("БОЛЛОО", [f"{device.name} төхөөрөмжтэй {verb}."], "wave")

    def ignore_rules(self, folder: Folder) -> None:
        if self.snapshot.service != "active":
            self.message("ЭХЛЭЭД SYNC-ИЙГ АСАА", ["Энэ тохиргоог засахын өмнө Sync асаалттай байх хэрэгтэй."], "question")
            return
        try:
            data = rest_json("db/ignores", query={"folder": folder.folder_id})
            rules = list(data.get("ignore", [])) if isinstance(data, dict) else []
        except CliError as error:
            self.message("ЖАГСААЛТ НЭЭГДСЭНГҮЙ", [one_line(str(error))], "cry")
            return
        selected = 0
        while True:
            lines = [f"  {CYAN}{BOLD}SYNC ХИЙХГҮЙ ЗҮЙЛС · {folder.label}{RESET}", ""]
            if rules:
                for index, rule in enumerate(rules):
                    marker = ">" if index == selected else " "
                    style = f"{CYAN}{BOLD}" if index == selected else DIM
                    lines.append(f"  {style}{marker} {rule}{RESET}")
            else:
                lines.append(f"  {DIM}Одоогоор алга. Бүх зүйл sync хийнэ.{RESET}")
            lines.extend(["", f"  {CYAN}{BOLD}A{RESET}  Sync хийхгүй зүйл нэмэх", f"  {RED}{BOLD}D{RESET}  Сонгосныг авах", f"  {DIM}↑/↓ Сонго   A Нэм   D Ав   ← Буцах{RESET}"])
            self.draw(lines, "question")
            event, value = self.terminal.read_event()
            if event == "up" and rules:
                selected = (selected - 1) % len(rules)
            elif event == "down" and rules:
                selected = (selected + 1) % len(rules)
            elif event == "left":
                return
            elif event == "text" and value.lower() == "a":
                values = self.prompt_fields("SYNC ХИЙХГҮЙ ЗҮЙЛ НЭМЭХ", (("rule", "Нэр эсвэл pattern (ж: *.tmp)", "", True),))
                if values and self.confirm("ЭНЭ ЗҮЙЛИЙГ АЛГАСАХ", f"'{values['rule']}' нэртэй зүйл sync хийхгүй байх уу?"):
                    try:
                        rest_json("db/ignores", method="POST", query={"folder": folder.folder_id}, payload={"ignore": [*rules, values["rule"]]})
                    except CliError as error:
                        self.message("ӨӨРЧИЛЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
                    else:
                        rules.append(values["rule"])
                        selected = len(rules) - 1
            elif event == "text" and value.lower() == "d" and rules:
                rule = rules[selected]
                if self.confirm("ЖАГСААЛТААС АВАХ", f"'{rule}' одоо дахин sync хийж болно. Зөв үү?"):
                    try:
                        rest_json("db/ignores", method="POST", query={"folder": folder.folder_id}, payload={"ignore": [item for item in rules if item != rule]})
                    except CliError as error:
                        self.message("ӨӨРЧИЛЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
                    else:
                        rules.pop(selected)
                        selected = max(0, min(selected, len(rules) - 1))

    def configure_versioning(self, folder: Folder) -> None:
        values = self.prompt_fields(
            "ХУУЧИН ХУВИЛБАР ХАДГАЛАХ",
            (("mode", "none / trashcan / simple / staggered / external", "none", True),),
        )
        if values is None:
            return
        if values["mode"] not in {"none", "trashcan", "simple", "staggered", "external"}:
            self.message("СОНГОЛТ БУРУУ", ["none, trashcan, simple, staggered эсвэл external гэж бичнэ."], "cry")
            return
        if not self.confirm("ХУУЧИН ХУВИЛБАР", f"'{folder.label}'-ийн mode-г {values['mode']} болгох уу?"):
            return
        try:
            mode = "" if values["mode"] == "none" else values["mode"]
            cli("config", "folders", folder.folder_id, "versioning", "type", "set", mode)
        except CliError as error:
            self.message("ӨӨРЧИЛЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
            return
        self.message("БОЛЛОО", [f"Хуучин хувилбар: {values['mode']}"], "wave")

    def scan_folder(self, folder: Folder) -> None:
        if self.snapshot.service != "active":
            self.message("ЭХЛЭЭД SYNC-ИЙГ АСАА", ["Хавтсыг шалгахын өмнө Sync асаалттай байх хэрэгтэй."], "question")
            return
        if not self.confirm("ОДОО ШАЛГАХ", f"'{folder.label}' хавтсан дахь өөрчлөлтийг одоо шалгах уу?"):
            return
        try:
            rest_json("db/scan", method="POST", query={"folder": folder.folder_id})
        except CliError as error:
            self.message("ШАЛГАЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
            return
        self.message("ШАЛГАЖ БАЙНА", [f"{folder.label} хавтсыг шалгаж эхэллээ."], "wave")

    def override_folder(self, folder: Folder) -> None:
        if folder.mode not in {"sendonly", "receiveonly"}:
            self.message("OVERRIDE UNAVAILABLE", ["Override is only meaningful for sendonly or receiveonly folders."], "question")
            return
        token = f"OVERRIDE {folder.folder_id}"
        if not self.typed_confirmation(
            "OVERRIDE CHANGES",
            "This can replace or delete data to make one side authoritative.",
            token,
        ):
            return
        try:
            cli("operations", "folder-override", folder.folder_id)
        except CliError as error:
            self.message("OVERRIDE FAILED", [one_line(str(error))], "cry")
            return
        self.message("OVERRIDE REQUESTED", ["Syncthing accepted the override operation."], "question")

    def delete_folder(self, folder: Folder) -> bool:
        token = f"REMOVE {folder.folder_id}"
        if not self.typed_confirmation(
            "REMOVE FOLDER",
            "This removes the folder from this Syncthing configuration and unshares it. Local files are not deleted by this command.",
            token,
        ):
            return False
        try:
            cli("config", "folders", folder.folder_id, "delete")
        except CliError as error:
            self.message("REMOVE FOLDER FAILED", [one_line(str(error))], "cry")
            return False
        self.message("FOLDER REMOVED", [f"{folder.label} was removed from Syncthing."], "wave")
        return True

    def toggle_folder(self, folder: Folder) -> None:
        if self.snapshot.service != "active":
            self.message("SERVICE REQUIRED", ["Start Syncthing before changing a folder setting."], "question")
            return
        target = not folder.paused
        verb = "pause" if target else "resume"
        if not self.confirm("FOLDER CHANGE", f"{verb.title()} '{folder.label}'?"):
            return
        try:
            cli("config", "folders", folder.folder_id, "paused", "set", str(target).lower())
        except CliError as error:
            self.message("FOLDER CHANGE FAILED", [one_line(str(error))], "cry")
            return
        self.message("FOLDER UPDATED", [f"{folder.label} is now {'paused' if target else 'active'}.", "No files were deleted."], "wave")

    def devices_menu(self) -> None:
        selected = 0
        while True:
            lines = [
                f"  {CYAN}{BOLD}МИНИЙ ТӨХӨӨРӨМЖҮҮД{RESET}",
                "",
                f"  {DIM}Энд утас, өөр компьютерээ холбоно.{RESET}",
                "",
            ]
            if self.snapshot.devices:
                for index, device in enumerate(self.snapshot.devices):
                    marker = ">" if index == selected else " "
                    style = f"{CYAN}{BOLD}" if index == selected else DIM
                    if device.paused:
                        state = f"{YELLOW}ТҮР ЗОГССОН{RESET}"
                    elif device.connected:
                        state = f"{GREEN}ХОЛБОГДСОН{RESET}"
                    else:
                        state = f"{DIM}ОДОО ХОЛБОГДООГҮЙ{RESET}"
                    lines.append(f"  {style}{marker} {device.name:<24} {state}{RESET}")
                    lines.append(f"  {DIM}    {device.device_id}{RESET}")
            else:
                lines.append(f"  {DIM}Одоогоор өөр төхөөрөмж нэмээгүй байна.{RESET}")
            lines.extend(["", f"  {CYAN}{BOLD}A{RESET}  Утас эсвэл компьютер нэмэх", f"  {DIM}↑/↓ Сонго   Enter Нээ   A Нэм   ← Буцах   R Шалга{RESET}"])
            self.draw(lines, "heart")
            event, value = self.terminal.read_event()
            if event == "up" and self.snapshot.devices:
                selected = (selected - 1) % len(self.snapshot.devices)
            elif event == "down" and self.snapshot.devices:
                selected = (selected + 1) % len(self.snapshot.devices)
            elif event == "left":
                return
            elif event == "text" and value.lower() == "r":
                self.refresh()
                if self.snapshot.devices:
                    selected = min(selected, len(self.snapshot.devices) - 1)
            elif event == "text" and value.lower() == "a":
                self.add_device()
                self.refresh()
                if self.snapshot.devices:
                    selected = min(selected, len(self.snapshot.devices) - 1)
            elif event in {"enter", "right"} and self.snapshot.devices:
                self.device_detail(self.snapshot.devices[selected])

    def add_device(self) -> None:
        if self.snapshot.service != "active":
            self.message("ЭХЛЭЭД SYNC-ИЙГ АСАА", ["Төхөөрөмж нэмэхийн өмнө Sync асаалттай байх хэрэгтэй."], "question")
            return
        values = self.prompt_fields(
            "ТӨХӨӨРӨМЖ НЭМЭХ",
            (
                ("device_id", "Утас дээр: Syncthing → Devices → Copy Device ID", "", True),
                ("name", "Нэр (ж: Миний утас)", "", True),
                ("address", "Хаяг (ихэнхдээ dynamic гэж үлдээнэ)", "dynamic", True),
            ),
        )
        if values is None:
            return
        if not self.confirm("ТӨХӨӨРӨМЖ НЭМЭХ", f"'{values['name']}' төхөөрөмжийг холбох уу?"):
            return
        try:
            cli(
                "config", "devices", "add",
                "--device-id", values["device_id"],
                "--name", values["name"],
            )
            cli("config", "devices", values["device_id"], "addresses", "add", values["address"])
        except CliError as error:
            self.message("НЭМЖ ЧАДСАНГҮЙ", [one_line(str(error))], "cry")
            return
        self.message("БОЛЛОО", [f"{values['name']} нэмэгдлээ.", "Одоо 'Миний хавтас' руу орж аль хавтсаа өгөхөө сонгоорой."], "celebrate")

    def device_detail(self, device: Device) -> None:
        while True:
            live_device = next((item for item in self.snapshot.devices if item.device_id == device.device_id), device)
            state = "Түр зогссон" if live_device.paused else "Холбогдсон" if live_device.connected else "Одоо холбогдоогүй"
            pause_action = "Төхөөрөмжийг үргэлжлүүлэх" if live_device.paused else "Төхөөрөмжийг түр зогсоох"
            lines = [
                f"  {CYAN}{BOLD}{live_device.name}{RESET}", "",
                f"  Төлөв          {state}",
                f"  {DIM}Device ID: {live_device.device_id}{RESET}",
                "",
                f"  {CYAN}{BOLD}E{RESET}  Нэр солих",
                f"  {CYAN}{BOLD}A{RESET}  Холбогдох хаяг засах",
                f"  {CYAN}{BOLD}P{RESET}  {pause_action}",
                f"  {RED}{BOLD}D{RESET}  Энэ төхөөрөмжийг салгах", "",
                f"  {DIM}F Дахин шалгах   ← Буцах{RESET}",
            ]
            self.draw(lines, "heart")
            event, value = self.terminal.read_event()
            if event == "left":
                return
            if event == "text" and value.lower() == "f":
                self.refresh()
            elif event == "text" and value.lower() == "e":
                self.edit_device(live_device)
                self.refresh()
            elif event == "text" and value.lower() == "a":
                self.device_addresses(live_device)
            elif event == "text" and value.lower() == "p":
                self.toggle_device(live_device)
                self.refresh()
            elif event == "text" and value.lower() == "d":
                if self.delete_device(live_device):
                    self.refresh()
                    return

    def edit_device(self, device: Device) -> None:
        values = self.prompt_fields("EDIT DEVICE", (("name", "Visible name", device.name, True),))
        if values is None or values["name"] == device.name:
            return
        if not self.confirm("EDIT DEVICE", f"Rename '{device.name}' to '{values['name']}'?"):
            return
        try:
            cli("config", "devices", device.device_id, "name", "set", values["name"])
        except CliError as error:
            self.message("EDIT DEVICE FAILED", [one_line(str(error))], "cry")
            return
        self.message("DEVICE UPDATED", ["Device name was saved."], "wave")

    def device_addresses(self, device: Device) -> None:
        try:
            data = cli_json("config", "devices", device.device_id, "dump-json")
            addresses = list(data.get("addresses", [])) if isinstance(data, dict) else []
        except CliError as error:
            self.message("ADDRESSES FAILED", [one_line(str(error))], "cry")
            return
        selected = 0
        while True:
            lines = [f"  {CYAN}{BOLD}ADDRESSES · {device.name}{RESET}", ""]
            if addresses:
                for index, address in enumerate(addresses):
                    marker = ">" if index == selected else " "
                    style = f"{CYAN}{BOLD}" if index == selected else DIM
                    lines.append(f"  {style}{marker} {address}{RESET}")
            else:
                lines.append(f"  {DIM}No configured addresses.{RESET}")
            lines.extend(["", f"  {CYAN}{BOLD}A{RESET}  Add address", f"  {RED}{BOLD}D{RESET}  Remove selected address", f"  {DIM}↑/↓ Select   A Add   D Remove   ← Back{RESET}"])
            self.draw(lines, "heart")
            event, value = self.terminal.read_event()
            if event == "up" and addresses:
                selected = (selected - 1) % len(addresses)
            elif event == "down" and addresses:
                selected = (selected + 1) % len(addresses)
            elif event == "left":
                return
            elif event == "text" and value.lower() == "a":
                values = self.prompt_fields("ADD ADDRESS", (("address", "Address", "", True),))
                if values and self.confirm("ADD ADDRESS", f"Add address '{values['address']}'?"):
                    try:
                        cli("config", "devices", device.device_id, "addresses", "add", values["address"])
                    except CliError as error:
                        self.message("ADD ADDRESS FAILED", [one_line(str(error))], "cry")
                    else:
                        addresses.append(values["address"])
                        selected = len(addresses) - 1
            elif event == "text" and value.lower() == "d" and addresses:
                address = addresses[selected]
                if self.confirm("REMOVE ADDRESS", f"Remove '{address}' from {device.name}?"):
                    try:
                        cli("config", "devices", device.device_id, "addresses", str(selected), "delete")
                    except CliError as error:
                        self.message("REMOVE ADDRESS FAILED", [one_line(str(error))], "cry")
                    else:
                        addresses.pop(selected)
                        selected = max(0, min(selected, len(addresses) - 1))

    def toggle_device(self, device: Device) -> None:
        target = not device.paused
        verb = "pause" if target else "resume"
        if not self.confirm("DEVICE CHANGE", f"{verb.title()} device '{device.name}'?"):
            return
        try:
            cli("config", "devices", device.device_id, "paused", "set", str(target).lower())
        except CliError as error:
            self.message("DEVICE CHANGE FAILED", [one_line(str(error))], "cry")
            return
        self.message("DEVICE UPDATED", [f"{device.name} is now {'paused' if target else 'active'}."], "wave")

    def delete_device(self, device: Device) -> bool:
        token = f"REMOVE {device.device_id}"
        if not self.typed_confirmation(
            "REMOVE DEVICE",
            "This removes the device and its folder-sharing relationships from local Syncthing configuration.",
            token,
        ):
            return False
        try:
            cli("config", "devices", device.device_id, "delete")
        except CliError as error:
            self.message("REMOVE DEVICE FAILED", [one_line(str(error))], "cry")
            return False
        self.message("DEVICE REMOVED", [f"{device.name} was removed from Syncthing."], "wave")
        return True

    def service_menu(self) -> None:
        active = self.snapshot.service == "active"
        selected = 0
        while True:
            action = "Sync-ийг унтраах" if active else "Sync-ийг асаах"
            state_color = GREEN if active else YELLOW
            lines = [
                f"  {CYAN}{BOLD}SYNC АСААХ / УНТРААХ{RESET}", "",
                f"  Одоогийн төлөв  {state_color}{'АСААЛТТАЙ' if active else 'УНТРААТАЙ'}{RESET}", "",
            ]
            options = (action, "Sync-ийг дахин асаах")
            for index, label in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(f"  {style}{marker} {index + 1}  {label}{RESET}")
            lines.extend(
                [
                    f"  {CYAN}{BOLD}R{RESET}  Төлөв дахин шалгах", "",
                    f"  {DIM}↑/↓ Сонго   Enter Ажиллуул   R Шалга   ← Буцах{RESET}",
                ]
            )
            self.draw(lines, "sitting")
            event, value = self.terminal.read_event()
            if event == "left":
                return
            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "text" and value.lower() == "r":
                self.refresh()
                active = self.snapshot.service == "active"
            elif event in {"enter", "right"} or (event == "text" and value in {"1", "2"}):
                if event == "text":
                    selected = int(value) - 1
                if selected == 0:
                    self.change_service(active)
                else:
                    self.restart_service()
                self.refresh()
                active = self.snapshot.service == "active"

    def change_service(self, active: bool) -> None:
        verb = "stop" if active else "start"
        explanation = "Stopping pauses all local syncing until you start it again." if active else "Starting enables local Syncthing syncing."
        if not self.confirm("SERVICE CHANGE", f"{verb.title()} Syncthing service? {explanation}"):
            return
        try:
            result = subprocess.run(
                ["systemctl", "--user", verb, SERVICE], check=False,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=15,
            )
        except (FileNotFoundError, subprocess.TimeoutExpired) as error:
            self.message("SERVICE CHANGE FAILED", [one_line(str(error))], "cry")
            return
        if result.returncode:
            self.message("SERVICE CHANGE FAILED", [one_line(result.stderr or result.stdout or "Unknown systemctl error")], "cry")
            return
        self.message("SERVICE UPDATED", [f"Syncthing service was told to {verb}."], "wave")

    def restart_service(self) -> None:
        if not self.confirm("RESTART SERVICE", "Restart Syncthing now? Active transfers reconnect afterward."):
            return
        try:
            result = subprocess.run(
                ["systemctl", "--user", "restart", SERVICE], check=False,
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=20,
            )
        except (FileNotFoundError, subprocess.TimeoutExpired) as error:
            self.message("RESTART FAILED", [one_line(str(error))], "cry")
            return
        if result.returncode:
            self.message("RESTART FAILED", [one_line(result.stderr or result.stdout or "Unknown systemctl error")], "cry")
            return
        self.message("SERVICE RESTARTED", ["Syncthing service restarted."], "wave")

    def open_web_gui(self) -> None:
        if self.snapshot.service != "active":
            self.message("WEB GUI UNAVAILABLE", ["Start Syncthing first, then open the Web GUI."], "question")
            return
        try:
            result = subprocess.run(
                ["xdg-open", GUI_URL], check=False, stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE, text=True, timeout=10,
            )
        except (FileNotFoundError, subprocess.TimeoutExpired) as error:
            self.message("WEB GUI FAILED", [one_line(str(error))], "cry")
            return
        if result.returncode:
            self.message("WEB GUI FAILED", [one_line(result.stderr)], "cry")
            return
        self.message("WEB GUI", [f"Opened {GUI_URL} in your browser."], "wave")

    def error_view(self) -> None:
        if self.snapshot.service != "active":
            self.message("ТУСЛАМЖ", ["Эхлээд Sync-ийг асаавал асуудал шалгаж болно."], "question")
            return
        selected = 0
        while True:
            lines = [f"  {CYAN}{BOLD}ТУСЛАМЖ / АСУУДАЛ{RESET}", ""]
            if self.snapshot.errors:
                lines.append(f"  {YELLOW}{len(self.snapshot.errors)} асуудал илэрсэн байна.{RESET}")
            else:
                lines.append(f"  {GREEN}Одоогоор асуудал алга.{RESET}")
            options = ("Юу болсон бэ?", "Асуудлын жагсаалтыг цэвэрлэх", "Сүүлийн дэлгэрэнгүй мэдээлэл")
            for index, label in enumerate(options):
                marker = ">" if index == selected else " "
                style = f"{CYAN}{BOLD}" if index == selected else DIM
                lines.append(f"  {style}{marker} {index + 1}  {label}{RESET}")
            lines.extend(["", f"  {DIM}↑/↓ Сонго   Enter Нээ   ← Буцах   R Шалга{RESET}"])
            self.draw(lines, "question")
            event, value = self.terminal.read_event()
            if event == "up":
                selected = (selected - 1) % len(options)
            elif event == "down":
                selected = (selected + 1) % len(options)
            elif event == "left":
                return
            elif event == "text" and value.lower() == "r":
                self.refresh()
            elif event in {"enter", "right"} or (event == "text" and value in {"1", "2", "3"}):
                if event == "text":
                    selected = int(value) - 1
                if selected == 0:
                    body = [one_line(error, 160) for error in self.snapshot.errors] or ["Одоогоор асуудал алга."]
                    self.paged("ОДООГИЙН АСУУДЛУУД", body, "question")
                elif selected == 1:
                    self.clear_errors()
                    self.refresh()
                else:
                    self.service_logs()

    def clear_errors(self) -> None:
        if not self.snapshot.errors:
            self.message("CLEAR ERRORS", ["There are no current errors to clear."], "celebrate")
            return
        if not self.confirm("CLEAR ERROR QUEUE", "Clear the displayed Syncthing error queue? This does not fix the underlying cause."):
            return
        try:
            cli("errors", "clear")
        except CliError as error:
            self.message("CLEAR ERRORS FAILED", [one_line(str(error))], "cry")
            return
        self.message("ERROR QUEUE CLEARED", ["Current Syncthing errors were cleared."], "wave")

    def service_logs(self) -> None:
        try:
            result = subprocess.run(
                ["journalctl", "--user", "-u", SERVICE, "--no-pager", "-n", "120"],
                check=False, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=12,
            )
        except (FileNotFoundError, subprocess.TimeoutExpired) as error:
            self.message("LOGS UNAVAILABLE", [one_line(str(error))], "cry")
            return
        if result.returncode:
            self.message("LOGS UNAVAILABLE", [one_line(result.stderr or "journalctl failed")], "cry")
            return
        self.paged("SYNCTHING SERVICE LOG", result.stdout.splitlines() or ["No journal entries."], "question")

    def pending_view(self) -> None:
        if self.snapshot.service != "active":
            self.message("PENDING", ["Start Syncthing to check pending offers."], "question")
            return
        try:
            devices = cli_json("show", "pending", "devices")
            folders = cli_json("show", "pending", "folders")
        except CliError as error:
            self.message("PENDING UNAVAILABLE", [one_line(str(error))], "cry")
            return
        device_lines = list(devices) if isinstance(devices, dict) else []
        folder_lines = list(folders) if isinstance(folders, dict) else []
        body = [
            f"Pending devices: {len(device_lines)}",
            f"Pending folders: {len(folder_lines)}",
            "",
            "Accept offers by adding the device or folder from their respective menus.",
        ]
        body.extend(f"· Device: {device_id}" for device_id in device_lines)
        body.extend(f"· Folder: {folder_id}" for folder_id in folder_lines)
        self.paged("PENDING OFFERS", body, "question")


def print_status() -> int:
    snapshot = collect_snapshot()
    print(f"service: {snapshot.service}")
    for folder in snapshot.folders:
        print(f"folder: {folder.label} ({folder.folder_id}) - {'paused' if folder.paused else 'active'}")
    for device in snapshot.devices:
        print(f"device: {device.name} - {'connected' if device.connected else 'offline'}")
    if snapshot.warning:
        print(f"info: {snapshot.warning}")
    return 0


def self_test() -> int:
    assert CONFIG_PATH.name == "config.xml"
    assert mode_label("sendreceive") == "хоёр тал руу"
    assert one_line("one\n two") == "one two"
    assert Folder("f", "Folder", "/tmp/f", "sendreceive", False, True, 3600, ()).label == "Folder"
    assert "yesko_dashboard.branding" in Path(__file__).read_text(encoding="utf-8")
    print("PASS: SYNCTHING-MANAGER self-test")
    return 0


def print_help() -> None:
    print("""usage: syn [status|--self-test|--help]

SYNCTHING-MANAGER

Open the friendly keyboard-first Syncthing manager.
It uses Syncthing's official local CLI and never displays API credentials.

commands:
  syn              open the interactive manager
  syn status       print a compact non-interactive status
  syn --self-test  validate the local launcher and code
""")


def main() -> int:
    arguments = sys.argv[1:]
    if arguments in (["--help"], ["-h"], ["help"]):
        print_help()
        return 0
    if arguments == ["--self-test"]:
        return self_test()
    if arguments == ["status"]:
        return print_status()
    if arguments:
        print("usage: syn [status|--self-test|--help]", file=sys.stderr)
        return 2
    try:
        with Terminal() as terminal:
            SyncthingManager(terminal).main_menu()
    except (ExitRequested, KeyboardInterrupt):
        return 0
    except (DashboardError, EOFError) as error:
        print(f"syn: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
