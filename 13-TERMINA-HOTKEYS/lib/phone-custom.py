#!/usr/bin/env python3
"""Interactive scrcpy settings. No connections change until Run is chosen."""

import argparse
import curses
from dataclasses import asdict, dataclass
import fcntl
import hashlib
import ipaddress
import json
import locale
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import textwrap
import tempfile
import threading
import time


@dataclass(frozen=True)
class Device:
    serial: str
    model: str
    connection: str


@dataclass
class Settings:
    connection: str = "USB"
    serial: str = ""
    endpoint: str = ""
    display: bool = True
    control: bool = True
    audio: int = 0
    quality: int = 0


QUALITIES = (
    ("Өндөр · 1920 / 60fps", 1920, "8M", 60),
    ("Дунд · 1280 / 30fps", 1280, "4M", 30),
    ("Хөнгөн · 800 / 30fps", 800, "2M", 30),
)


def discover():
    try:
        result = subprocess.run(
            ["adb", "devices", "-l"], capture_output=True, text=True,
            timeout=5, check=True,
        )
    except (OSError, subprocess.SubprocessError):
        return [], "ADB төхөөрөмж уншиж чадсангүй. Кабель, adb-г шалгаад r дарна уу."
    devices = []
    for line in result.stdout.splitlines():
        parts = line.split()
        if len(parts) < 2 or parts[1] != "device" or parts[0].startswith("emulator-"):
            continue
        fields = dict(part.split(":", 1) for part in parts[2:] if ":" in part)
        if "usb" in fields:
            connection = "USB"
        elif ":" in parts[0] or "_adb-tls-connect" in parts[0]:
            connection = "Wi-Fi"
        else:
            continue
        devices.append(Device(parts[0], fields.get("model", parts[0]).replace("_", " "), connection))
    return devices, ""


def normalize_endpoint(value):
    value = value.strip()
    match = re.fullmatch(r"([A-Za-z0-9][A-Za-z0-9._-]*|\[[0-9A-Fa-f:]+\])(?::([0-9]{1,5}))?", value)
    if not match or not 1 <= int(match[2] or 5555) <= 65535:
        raise ValueError("IP[:порт] оруулна уу. Жишээ: 192.168.1.20:5555")
    return f"{match[1]}:{int(match[2] or 5555)}"


def state_directory():
    return Path(os.environ.get("XDG_STATE_HOME") or Path.home() / ".local/state") / "yesko-phone"


def wifi_state_file():
    return state_directory() / "last-wifi.json"


def legacy_wifi_records():
    cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "phone-use"
    for name in ("last-wireless-endpoint", "last-ip"):
        try:
            yield {"endpoint": (cache / name).read_text(encoding="utf-8"), "model": "", "identity": ""}
        except (OSError, UnicodeError):
            continue


def saved_devices():
    try:
        state = json.loads(wifi_state_file().read_text(encoding="utf-8"))
    except (OSError, ValueError):
        state = {}
    if not isinstance(state, dict):
        state = {}
    records = state.get("devices")
    if not isinstance(records, list):
        records = [state, *legacy_wifi_records()]

    devices = []
    endpoints = set()
    identities = set()
    for record in records:
        if not isinstance(record, dict) or not all(
            isinstance(record.get(key), str) for key in ("endpoint", "model", "identity")
        ):
            continue
        try:
            endpoint = normalize_endpoint(record["endpoint"])
        except ValueError:
            continue
        identity = record["identity"]
        key = endpoint.casefold()
        if key in endpoints or identity in identities:
            continue
        endpoints.add(key)
        if identity:
            identities.add(identity)
        devices.append({"endpoint": endpoint, "model": record["model"], "identity": identity})
    return devices


def saved_wifi():
    return next(iter(saved_devices()), None)


def update_wifi_history(update):
    path = wifi_state_file()
    path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    with (path.parent / "wifi-history.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        devices = update(saved_devices())
        with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as handle:
            temporary = Path(handle.name)
            try:
                json.dump({"devices": devices}, handle, ensure_ascii=False)
                handle.write("\n")
                handle.flush()
                os.fsync(handle.fileno())
                os.replace(temporary, path)
            finally:
                temporary.unlink(missing_ok=True)


def remember_wifi(endpoint, model, identity):
    record = {"endpoint": normalize_endpoint(endpoint), "model": model, "identity": identity}

    def record_latest(devices):
        others = [previous for previous in devices
                  if previous["endpoint"].casefold() != record["endpoint"].casefold()
                  and (not identity or previous["identity"] != identity)]
        return [record, *others]

    update_wifi_history(record_latest)
    return record


def forget_wifi(endpoint, identity):
    endpoint = normalize_endpoint(endpoint).casefold()

    def remove_saved(devices):
        remaining = [record for record in devices
                     if (record["endpoint"].casefold(), record["identity"]) != (endpoint, identity)]
        if len(remaining) == len(devices):
            raise ValueError("This saved entry has changed. Refresh the list and try again.")
        return remaining

    update_wifi_history(remove_saved)


def adb_command(*arguments, timeout=5, input_text=None):
    try:
        return subprocess.run(["adb", *arguments], capture_output=True, text=True,
                              timeout=timeout, check=False, input=input_text)
    except (OSError, subprocess.SubprocessError) as exc:
        raise ValueError(f"ADB хүсэлт амжилтгүй: {exc}") from exc


def adb_property(target, name):
    try:
        result = adb_command("-s", target, "shell", "getprop", name)
        return result.stdout.strip() if result.returncode == 0 else ""
    except ValueError:
        return ""


def wifi_endpoint(target):
    if ":" in target:
        try:
            return normalize_endpoint(target)
        except ValueError:
            return ""
    if "_adb-tls-connect" not in target:
        return ""
    try:
        services = adb_command("mdns", "services")
    except ValueError:
        return ""
    if services.returncode:
        return ""
    endpoint_candidates = set()
    service = "_adb-tls-connect._tcp"
    instance = target.rstrip(".").removesuffix(f".{service}")
    for line in services.stdout.splitlines():
        tokens = line.split()
        if len(tokens) < 3 or (tokens[0].rstrip("."), tokens[1].rstrip(".")) != (instance, service):
            continue
        try:
            endpoint_candidates.add(normalize_endpoint(tokens[-1]))
        except ValueError:
            continue
    return endpoint_candidates.pop() if len(endpoint_candidates) == 1 else ""


def remember_target(target, model="", *, expected_identity=""):
    endpoint = wifi_endpoint(target)
    if not endpoint:
        return None
    previous = next((record for record in saved_devices()
                     if record["endpoint"].casefold() == endpoint.casefold()), None)
    identity = adb_property(target, "ro.serialno")
    required = expected_identity or (previous["identity"] if previous else "")
    if required and identity != required:
        if not identity:
            raise ValueError("Хадгалсан утасны таних дугаарыг баталгаажуулж чадсангүй.")
        raise ValueError("Хадгалсан Wi-Fi хаяг дээр өөр утас байна. Утасныхаа одоогийн IP:портыг шалгана уу.")
    model = model or adb_property(target, "ro.product.model")
    if previous:
        model = model or previous["model"]
    return remember_wifi(endpoint, model, identity)


def explicit_endpoint(value):
    endpoint = normalize_endpoint(value)
    if ":" not in value.rsplit("]", 1)[-1]:
        raise ValueError("Wireless debugging дэлгэц дээрх IP хаяг болон портыг хамт оруулна уу.")
    return endpoint


def pair_wifi(pair_endpoint, connect_endpoint, code):
    pair_endpoint = explicit_endpoint(pair_endpoint)
    connect_endpoint = explicit_endpoint(connect_endpoint)
    if pair_endpoint.rsplit(":", 1)[0].casefold() != connect_endpoint.rsplit(":", 1)[0].casefold():
        raise ValueError("Pairing болон үндсэн Wireless debugging хаяг нэг IP дээр байх ёстой.")
    if pair_endpoint.casefold() == connect_endpoint.casefold():
        raise ValueError("Pairing болон үндсэн Wireless debugging порт тусдаа байна.")
    if not re.fullmatch(r"[0-9]{6}", code):
        raise ValueError("Pairing code яг 6 оронтой байна.")
    result = adb_command("pair", pair_endpoint, timeout=20, input_text=code + "\n")
    if result.returncode or not any(line.startswith("Successfully paired") for line in result.stdout.splitlines()):
        detail = (result.stderr.strip() or result.stdout.strip()).replace(code, "******")
        raise ValueError(f"Pairing амжилтгүй: {detail}")
    verify_target(Settings(connection="Wi-Fi", endpoint=connect_endpoint), connect_endpoint)
    model = adb_property(connect_endpoint, "ro.product.model")
    # Explicit pairing authorizes a new pairing even when Android reuses an old port.
    remember_wifi(connect_endpoint, model, adb_property(connect_endpoint, "ro.serialno"))
    return Device(connect_endpoint, model or connect_endpoint, "Wi-Fi")


def scrcpy_command(settings, serial):
    _, size, bitrate, fps = QUALITIES[settings.quality]
    command = ["scrcpy", "--serial", serial, "--no-terminal-title", "--window-title=Phone · Custom",
               "--verbosity=info",
               f"--max-size={size}", f"--video-bit-rate={bitrate}", f"--max-fps={fps}"]
    if not settings.control:
        command += ["--no-control"]
    if settings.audio == 0:
        command += ["--no-audio"]
    else:
        command += ["--audio-source=output", "--require-audio"]
    return command


def prepare_target(settings, devices):
    if not shutil.which("adb"):
        raise ValueError("adb команд олдсонгүй.")
    if settings.display and not shutil.which("scrcpy"):
        raise ValueError("scrcpy команд олдсонгүй.")
    if settings.serial:
        if not any(d.serial == settings.serial and d.connection == settings.connection for d in devices):
            raise ValueError("Сонгосон утас олдсонгүй. r дарж дахин хайна уу.")
        return settings.serial
    if settings.connection == "Wi-Fi":
        return normalize_endpoint(settings.endpoint)
    raise ValueError("Зөвшөөрөгдсөн USB утас алга. Кабель, USB debugging-г шалгана уу.")


def setup_wifi_via_usb(serial, devices, progress=None):
    """Enable TCP/IP only on the chosen USB phone and verify its Wi-Fi identity."""
    device = next((d for d in devices if d.serial == serial and d.connection == "USB"), None)
    if device is None:
        raise ValueError("Зөвшөөрөгдсөн USB утас сонгоно уу.")

    def stage(text):
        if progress:
            progress(text)

    def adb(arguments, timeout=5):
        try:
            return subprocess.run(["adb", *arguments], capture_output=True, text=True,
                                  timeout=timeout, check=False)
        except (OSError, subprocess.SubprocessError) as exc:
            raise ValueError(f"ADB хүсэлт амжилтгүй: {exc}") from exc

    stage("USB утас болон Wi-Fi хаягийг шалгаж байна…")
    state = adb(["-s", serial, "get-state"])
    if state.returncode or state.stdout.strip() != "device":
        raise ValueError("Сонгосон USB утас бэлэн биш байна. Кабель, зөвшөөрлөө шалгаад дахин хайна уу.")
    identity = adb(["-s", serial, "shell", "getprop", "ro.serialno"])
    if identity.returncode or not identity.stdout.strip():
        raise ValueError("USB утасны таних дугаарыг уншиж чадсангүй.")
    identity = identity.stdout.strip()
    addresses = adb(["-s", serial, "shell", "ip", "-o", "-4", "addr", "show"])
    if addresses.returncode:
        raise ValueError("Утасны Wi-Fi хаягийг уншиж чадсангүй.")
    candidates = set()
    for line in addresses.stdout.splitlines():
        parts = line.split()
        if len(parts) < 4 or not re.fullmatch(r"(?:s?wlan|wifi|ap|softap)\d+(?:@[\w.-]+)?", parts[1]):
            continue
        try:
            address = ipaddress.IPv4Address(parts[parts.index("inet") + 1].split("/")[0])
        except (ValueError, IndexError):
            continue
        if not (address.is_loopback or address.is_link_local or address.is_unspecified or address.is_multicast):
            candidates.add(str(address))
    if not candidates:
        raise ValueError("Wi-Fi / hotspot IP олдсонгүй. Утас, компьютероо нэг Wi-Fi эсвэл утасны hotspot-д холбоно уу.")
    if len(candidates) != 1:
        raise ValueError("Утас хэд хэдэн Wi-Fi хаягтай байна. Ашиглахгүй Wi-Fi / hotspot холболтоо түр унтраана уу.")
    endpoint = f"{candidates.pop()}:5555"
    stage("USB-ээр Wi-Fi ADB-г идэвхжүүлж байна · порт 5555…")
    enabled = adb(["-s", serial, "tcpip", "5555"], timeout=8)
    if enabled.returncode:
        detail = (enabled.stderr.strip() or enabled.stdout.strip())[:300]
        raise ValueError(f"Wi-Fi ADB идэвхжсэнгүй: {detail}")
    for attempt in range(6):
        stage(f"Wi-Fi холболтыг шалгаж байна · {endpoint} · оролдлого {attempt + 1}/6")
        try:
            connected = adb(["connect", endpoint], timeout=3)
            ready = adb(["-s", endpoint, "get-state"], timeout=2)
        except ValueError:
            ready = None
        if ready is not None and not connected.returncode and not ready.returncode and ready.stdout.strip() == "device":
            try:
                remote = adb(["-s", endpoint, "shell", "getprop", "ro.serialno"])
            except ValueError as exc:
                raise ValueError("Wi-Fi ADB идэвхжсэн боловч утасны таних дугаарыг баталгаажуулж чадсангүй.") from exc
            if remote.returncode or not remote.stdout.strip():
                raise ValueError("Wi-Fi ADB идэвхжсэн боловч утасны таних дугаарыг баталгаажуулж чадсангүй.")
            if remote.stdout.strip() != identity:
                raise ValueError("Wi-Fi хаяг дээр өөр утас байна. Зорьсон утасны холболтыг дахин шалгана уу.")
            remember_wifi(endpoint, device.model, identity)
            return Device(endpoint, device.model, "Wi-Fi")
        if attempt < 5:
            time.sleep(0.5)
    raise ValueError(f"Wi-Fi ADB идэвхжсэн боловч {endpoint} холбогдсонгүй. USB-г салгалгүй, ижил сүлжээ болон утасны firewall-аа шалгана уу.")


def pactl_audio_streams():
    """Return sink-input id -> (application, muted, process id), or None."""
    try:
        result = subprocess.run(
            ["pactl", "-f", "json", "list", "sink-inputs"],
            capture_output=True, text=True, timeout=3, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if result.returncode:
        return None
    try:
        entries = json.loads(result.stdout)
    except (TypeError, json.JSONDecodeError):
        return None
    if not isinstance(entries, list):
        return None
    streams = {}
    for entry in entries:
        if not isinstance(entry, dict) or not isinstance(entry.get("index"), int):
            continue
        properties = entry.get("properties")
        if not isinstance(properties, dict):
            continue
        raw_pid = properties.get("application.process.id")
        process_id = int(raw_pid) if str(raw_pid).isdigit() and int(raw_pid) > 0 else None
        streams[entry["index"]] = (
            str(properties.get("application.name", "")), bool(entry.get("mute")), process_id,
        )
    return streams


def unmute_new_scrcpy_audio(before, stop, process=None, timeout=15):
    """Unmute only the scrcpy stream created for this Custom session.

    WirePlumber may remember a muted state for later scrcpy streams.
    """
    deadline = time.monotonic() + timeout
    own_pid = getattr(process, "pid", None)
    while not stop.is_set() and time.monotonic() < deadline:
        if process is not None and process.poll() is not None:
            return False
        streams = pactl_audio_streams()
        if streams is None:
            return False
        for index, (application, muted, process_id) in streams.items():
            if index in before or application != "scrcpy":
                continue
            if own_pid is not None and process_id is not None and process_id != own_pid:
                continue
            if muted:
                try:
                    subprocess.run(
                        ["pactl", "set-sink-input-mute", str(index), "0"],
                        capture_output=True, text=True, timeout=3, check=False,
                    )
                except (OSError, subprocess.SubprocessError):
                    return False
            return True
        stop.wait(0.2)
    return False


def run_scrcpy_with_audio(command):
    """Keep the running scrcpy stream audible despite a saved mute state."""
    before = pactl_audio_streams()
    if before is None:
        return subprocess.run(command, check=False).returncode
    process = subprocess.Popen(command)
    stop = threading.Event()
    watcher = threading.Thread(
        target=unmute_new_scrcpy_audio, args=(set(before), stop, process),
        name="phone-audio-unmute", daemon=True,
    )
    watcher.start()
    try:
        return process.wait()
    finally:
        stop.set()
        watcher.join(timeout=1)


def verify_target(settings, target):
    if settings.connection == "Wi-Fi" and not settings.serial:
        result = adb_command("connect", target, timeout=12)
        if result.returncode:
            raise ValueError(f"Wi-Fi холбогдсонгүй: {result.stderr.strip() or result.stdout.strip()}")
    result = adb_command("-s", target, "get-state")
    if result.returncode or result.stdout.strip() != "device":
        raise ValueError(f"{target} бэлэн биш байна. USB debugging / Wireless debugging зөвшөөрлөө шалгана уу.")


def mirror(settings, target):
    command = scrcpy_command(settings, target)
    if settings.audio and shutil.which("pactl"):
        return run_scrcpy_with_audio(command)
    return subprocess.run(command, check=False).returncode


WIFI_SAVE_WARNING = "Wi-Fi IP:портыг хадгалж чадсангүй."


def launch(settings, target, model="", *, expected_identity=""):
    """Use argument vectors and explicit targets; never enable TCP/IP implicitly."""
    verify_target(settings, target)
    if settings.connection == "Wi-Fi":
        if remember_target(target, model, expected_identity=expected_identity) is None:
            print(WIFI_SAVE_WARNING, flush=True)
    if not settings.display:
        print(f"Холболт бэлэн: {target}")
        return 0
    print(f"Утас: {target} · {settings.connection}", flush=True)
    return mirror(settings, target)


class PhoneSession:
    """A separate phone process whose output never writes into the menu PTY."""

    def __init__(self, target, payload):
        self.target = target
        self.output = tempfile.TemporaryFile()
        try:
            self.process = subprocess.Popen(
                [sys.executable, str(Path(__file__).resolve()), "--worker", json.dumps(payload)],
                stdin=subprocess.DEVNULL, stdout=self.output, stderr=subprocess.STDOUT,
                start_new_session=True,
            )
        except BaseException:
            self.output.close()
            raise

    def log_tail(self):
        size = os.fstat(self.output.fileno()).st_size
        return os.pread(self.output.fileno(), min(size, 4096), max(0, size - 4096)).decode("utf-8", "replace")

    def video_ready(self):
        # scrcpy logs the texture dimensions after initializing the mirrored display.
        return re.search(r"\bTexture: [0-9]+x[0-9]+\b", self.log_tail()) is not None

    def status(self):
        code = self.process.poll()
        tail = self.log_tail()
        note = f" · {WIFI_SAVE_WARNING}" if WIFI_SAVE_WARNING in tail else ""
        if code is None:
            if self.video_ready():
                return f"Утасны дэлгэц нээлттэй: {self.target}{note}"
            return f"Холболтыг шалгаж байна: {self.target}"
        if code == 0:
            if "Холболт бэлэн:" in tail:
                return f"Холболт бэлэн: {self.target}{note}"
            return f"Сесс дууслаа: {self.target}{note}"
        lines = [line.strip() for line in tail.splitlines() if line.strip()]
        detail = re.sub(r"[\x00-\x1f\x7f]", "", lines[-1])[:180] if lines else ""
        return f"Сесс зогслоо · код {code}: {detail}"

    def close_log(self):
        # The worker owns its inherited descriptor until the phone session ends.
        self.process.poll()
        self.output.close()


def start_session(sessions, target, payload):
    previous = sessions.get(target)
    if previous is not None and previous.process.poll() is None:
        return previous, False
    if previous is not None:
        previous.close_log()
    session = PhoneSession(target, payload)
    sessions[target] = session
    return session, True


def worker(payload):
    settings = Settings(**payload["settings"])
    target = payload["target"]
    model = payload.get("model", "")
    identity = payload.get("identity", "")
    if not settings.display:
        return launch(settings, target, model, expected_identity=identity)
    directory = state_directory()
    directory.mkdir(mode=0o700, parents=True, exist_ok=True)
    filename = hashlib.sha256(target.encode()).hexdigest()
    with (directory / f"{filename}.lock").open("a") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError as exc:
            raise ValueError("Энэ утасны дэлгэц аль хэдийн нээлттэй байна.") from exc
        if payload.get("verified"):
            return mirror(settings, target)
        return launch(settings, target, model, expected_identity=identity)


def put(screen, y, x, text, width, style=0):
    if width <= 0:
        return
    text = str(text).replace("\n", " ").replace("\r", " ")
    if len(text) > width:
        text = text[:max(0, width - 1)] + "…"
    try:
        screen.addstr(y, x, text, style)
    except curses.error:
        pass


def frame(screen, title):
    screen.erase()
    rows, cols = screen.getmaxyx()
    if rows < 18 or cols < 42:
        put(screen, 0, 0, "Терминалаа томруулна уу: 42×18 · Esc буцах", cols - 1)
        return None
    width, height = cols - 2, rows
    top, left = 0, 1
    accent = curses.color_pair(1)
    put(screen, top, left, "╭" + "─" * (width - 2) + "╮", width, accent)
    put(screen, top + height - 1, left, "╰" + "─" * (width - 2) + "╯", width, accent)
    for y in range(top + 1, top + height - 1):
        put(screen, y, left, "│", 1, accent)
        put(screen, y, left + width - 1, "│", 1, accent)
    put(screen, top + 1, left + 2, title, width - 4, accent | curses.A_BOLD)
    return top, left, width, height


def paragraph(screen, y, x, text, width, limit=3, style=0):
    lines = textwrap.wrap(text, max(1, width), break_long_words=True)
    for i, line in enumerate(lines[:limit]):
        put(screen, y + i, x, line, width, style)


def init_colors():
    if curses.has_colors():
        curses.start_color()
        curses.use_default_colors()
        curses.init_pair(1, curses.COLOR_CYAN, -1)
        curses.init_pair(2, curses.COLOR_WHITE, curses.COLOR_BLUE)
        curses.init_pair(3, curses.COLOR_YELLOW, -1)
        curses.init_pair(4, curses.COLOR_GREEN, -1)


def move_selection(rows, index, direction, display):
    for _ in rows:
        index = (index + direction) % len(rows)
        if display or rows[index][0] not in ("audio", "quality", "control"):
            return index
    return index


def pick_device(screen, choices, current):
    index = next((i for i, (serial, _) in enumerate(choices) if serial == current), 0)
    while True:
        box = frame(screen, "УТАС СОНГОХ")
        if box:
            top, left, width, height = box
            put(screen, top + 2, left + 3, f"{len(choices)} сонголт · {index + 1}/{len(choices)}", width - 6, curses.A_DIM)
            capacity = max(1, (height - 8) // 2)
            start = max(0, index - capacity + 1)
            for i, (_, label) in enumerate(choices[start:start + capacity]):
                active = i + start == index
                model, _, serial = label.partition(" · ")
                row = top + 4 + 2 * i
                style = curses.color_pair(2) | curses.A_BOLD if active else 0
                put(screen, row, left + 3, (("› " if active else "  ") + model).ljust(width - 6), width - 6, style)
                put(screen, row + 1, left + 5, serial, width - 8, curses.A_DIM)
            put(screen, top + height - 3, left + 3, "↑↓ сонгох · Enter батлах · Esc буцах", width - 6)
        screen.refresh()
        key = screen.get_wch()
        if key in ("\x1b", "q"):
            return current
        if not box:
            continue
        if key in (curses.KEY_UP, "k"):
            index = (index - 1) % len(choices)
        elif key in (curses.KEY_DOWN, "j"):
            index = (index + 1) % len(choices)
        elif key in ("\n", "\r", curses.KEY_ENTER):
            return choices[index][0]


def edit_endpoint(screen, original, *, title="WI-FI · IP ХАЯГ", pairing=False):
    value, error = original, ""
    while True:
        box = frame(screen, title)
        if box:
            top, left, width, height = box
            put(screen, top + 3, left + 2, "Нэг сүлжээ · Wireless debugging бэлэн байна.", width - 4)
            put(screen, top + 5, left + 2, "IP:порт" if pairing else "IP[:порт]  (портын анхны утга: 5555)", width - 4)
            put(screen, top + 7, left + 2, "> " + value[-(width - 7):] + "▏", width - 4, curses.A_REVERSE)
            put(screen, top + 10, left + 2, error or "Жишээ: 192.168.1.20:5555", width - 4)
            put(screen, top + height - 3, left + 2, "Enter батлах · Ctrl+U цэвэрлэх · Esc буцах", width - 4)
        screen.refresh()
        key = screen.get_wch()
        if key == "\x1b":
            return original
        if not box:
            continue
        if key in ("\n", "\r", curses.KEY_ENTER):
            try:
                return explicit_endpoint(value) if pairing else normalize_endpoint(value)
            except ValueError as exc:
                error = str(exc)
        elif key in (curses.KEY_BACKSPACE, "\x7f", "\b"):
            value, error = value[:-1], ""
        elif key == "\x15":
            value, error = "", ""
        elif isinstance(key, str) and key.isascii() and (key.isalnum() or key in ".:_-[]") and len(value) < 253:
            value, error = value + key, ""


def read_pairing_code(screen):
    code = ""
    while True:
        box = frame(screen, "WIRELESS DEBUGGING · PAIRING CODE")
        if box:
            top, left, width, height = box
            put(screen, top + 4, left + 3, "Утасны зургаан оронтой кодыг оруулна уу.", width - 6)
            put(screen, top + 7, left + 3, "●" * len(code) + "○" * (6 - len(code)), width - 6, curses.A_BOLD)
            put(screen, top + height - 3, left + 3, "Enter батлах · Esc буцах", width - 6)
        screen.refresh()
        key = screen.get_wch()
        if key == "\x1b":
            return ""
        if key in ("\n", "\r", curses.KEY_ENTER) and len(code) == 6:
            return code
        if key in (curses.KEY_BACKSPACE, "\x7f", "\b"):
            code = code[:-1]
        elif isinstance(key, str) and key in "0123456789" and len(code) < 6:
            code += key


def terminal_pairing(screen):
    pair_endpoint = edit_endpoint(screen, "", title="WIRELESS DEBUGGING · PAIRING IP:PORT", pairing=True)
    if not pair_endpoint:
        return None
    connect_endpoint = edit_endpoint(screen, "", title="WIRELESS DEBUGGING · ҮНДСЭН IP:PORT", pairing=True)
    if not connect_endpoint:
        return None
    code = read_pairing_code(screen)
    if not code:
        return None
    return pair_wifi(pair_endpoint, connect_endpoint, code)


def custom_menu(screen, sessions):
    curses.curs_set(0)
    init_colors()
    saved = saved_wifi()
    settings = Settings(connection="Wi-Fi", endpoint=saved["endpoint"]) if saved else Settings()
    devices, message = discover()

    def choices():
        result = [(d.serial, f"{d.model} · {d.serial}") for d in devices if d.connection == settings.connection]
        if settings.connection == "Wi-Fi":
            label = "IP хаяг оруулах"
            if saved and saved["endpoint"] == settings.endpoint:
                label = f'{saved["model"] or "Хадгалсан утас"} · {saved["endpoint"]}'
            result.append(("", label))
        return result

    def reset_device():
        options = choices()
        if settings.serial not in [serial for serial, _ in options]:
            settings.serial = options[0][0] if options else ""

    reset_device()
    index = 0
    last_session, last_status = None, ""
    while True:
        if last_session is not None:
            status = last_session.status()
            if status != last_status:
                message, last_status = status, status
        options = choices()
        device_label = next((label for serial, label in options if serial == settings.serial), "USB утас алга")
        rows = [("connection", "Холболт", settings.connection), ("device", "Утас", device_label)]
        if settings.connection == "Wi-Fi" and not settings.serial:
            rows.append(("endpoint", "IP:порт", settings.endpoint or "Оруулах…"))
        if settings.connection == "Wi-Fi":
            rows += [("wifi_setup", "USB → Wi-Fi", "Холболт бэлдэх"),
                     ("pair", "Wireless debugging", "Кодоор холбох")]
        rows += [("display", "Дэлгэц", "Нээх" if settings.display else "Зөвхөн холбох"),
                 ("control", "Удирдлага", "Гар + хулгана" if settings.control else "Зөвхөн харах"),
                 ("audio", "Дуу", ("Утсан дээр", "Компьютерт")[settings.audio]),
                 ("quality", "Чанар", QUALITIES[settings.quality][0]),
                 ("run", "", "▶ Ажиллуулах")]
        index = min(index, len(rows) - 1)
        name = rows[index][0]
        hints = {
            "connection": "USB кабель эсвэл нэг сүлжээний Wi-Fi холболт.",
            "device": "Enter: утасны жагсаалт · r: дахин хайх",
            "endpoint": "Enter: IP:порт оруулах / засах",
            "wifi_setup": "Enter: USB утсаа сонгоод Wi-Fi ADB-г бэлдэнэ. Компьютер, утас нэг сүлжээнд байна. Pairing код хэрэггүй.",
            "pair": "Утасны Wireless debugging дээрх pairing IP:порт, үндсэн IP:порт болон зургаан оронтой код.",
            "display": "Зөвхөн холбох үед scrcpy дэлгэц нээхгүй.",
            "control": "Зөвхөн харах үед утсыг компьютероос удирдахгүй.",
            "audio": "Компьютерт дамжуулахад Android 11+ шаардлагатай.",
            "quality": "Дэлгэцийн дээд хэмжээ / fps. Хөнгөн нь бага ачаалалтай.",
            "run": "Сонгосон тохиргоогоор холбогдоно.",
        }
        try:
            target = prepare_target(settings, devices)
            ready, readiness = True, "Сонголт бэлэн"
        except ValueError as exc:
            target, ready, readiness = "", False, str(exc)
        box = frame(screen, "PHONE  /  ӨӨРИЙН ТОХИРГОО")
        if box:
            top, left, width, height = box
            wide, spacious = width >= 94, height >= 24
            form_width = min(58, width // 2) if wide else width - 6
            put(screen, top + 2, left + 3,
                f"{settings.connection} · {len([d for d in devices if d.connection == settings.connection])} утас олдсон · r дахин хайх",
                width - 6, curses.A_DIM)
            if spacious:
                connection_count = next(i for i, row in enumerate(rows) if row[0] == "display")
                put(screen, top + 4, left + 3, "ХОЛБОЛТ", form_width, curses.color_pair(1) | curses.A_BOLD)
                put(screen, top + 6 + connection_count, left + 3, "ДЭЛГЭЦ БА ДУУ",
                    form_width, curses.color_pair(1) | curses.A_BOLD)
            for i, (key, label, value) in enumerate(rows):
                active = i == index
                disabled = not settings.display and key in ("audio", "quality", "control")
                if disabled:
                    value = "— Зөвхөн холбох"
                text = ("› " if active else "  ") + (f"{label:<11} ‹ {value} ›" if key != "run" else value)
                if key in ("wifi_setup", "pair"):
                    text = ("› " if active else "  ") + f"{label} · {value}  ↵"
                if spacious:
                    y = top + 6 + i + (1 if i >= connection_count else 0)
                else:
                    y = top + 3 + i
                style = curses.color_pair(2) | curses.A_BOLD if active else curses.A_DIM if disabled else 0
                if key == "run" and not ready:
                    text = ("› " if active else "  ") + "Ажиллуулах · тохиргоо дутуу"
                    if not active:
                        style = curses.color_pair(3)
                put(screen, y, left + 3, text.ljust(form_width), form_width, style)
            if wide:
                divider = left + form_width + 5
                for y in range(top + 4, top + height - 6):
                    put(screen, y, divider, "│", 1, curses.color_pair(1))
                detail_x, detail_width = divider + 3, width - form_width - 12
                put(screen, top + 4, detail_x, "СОНГОСОН ТОХИРГОО", detail_width, curses.color_pair(1) | curses.A_BOLD)
                put(screen, top + 6, detail_x, rows[index][1] or "Ажиллуулах", detail_width, curses.A_BOLD)
                paragraph(screen, top + 8, detail_x, hints[name], detail_width, limit=3)
                if height >= 24:
                    put(screen, top + 12, detail_x, "УТАС", detail_width, curses.A_DIM)
                    paragraph(screen, top + 13, detail_x, target or "Сонгоогүй", detail_width, limit=2)
                    put(screen, top + 16, detail_x, "СОНГОЛТЫН ТӨЛӨВ", detail_width, curses.A_DIM)
                    paragraph(screen, top + 17, detail_x, readiness, detail_width, limit=3,
                              style=curses.color_pair(4 if ready else 3))
            footer_y = top + height - 5
            paragraph(screen, footer_y, left + 3, message or (hints[name] if not wide or name == "wifi_setup" else readiness),
                      width - 6, limit=2, style=curses.color_pair(3) if message or not ready else curses.A_DIM)
            put(screen, top + height - 3, left + 3, "↑↓ / Tab сонгох · ←→ өөрчлөх · r хайх", width - 6)
            put(screen, top + height - 2, left + 3, "Enter засах/нээх · Esc буцах", width - 6)
        screen.refresh()
        screen.timeout(400 if last_session is not None and last_session.process.returncode is None else -1)
        try:
            key = screen.get_wch()
        except curses.error:
            continue
        screen.timeout(-1)
        if key in ("\x1b", "q"):
            return None
        if not box:
            continue
        if key == "r":
            devices, message = discover()
            saved = saved_wifi()
            if settings.connection == "Wi-Fi" and not settings.endpoint and saved:
                settings.endpoint = saved["endpoint"]
            reset_device()
            continue
        if key in (curses.KEY_UP, curses.KEY_BTAB, "k"):
            index = move_selection(rows, index, -1, settings.display)
            continue
        if key in (curses.KEY_DOWN, "j", "\t"):
            index = move_selection(rows, index, 1, settings.display)
            continue
        if key == curses.KEY_HOME:
            index = 0
            continue
        if key == curses.KEY_END:
            index = len(rows) - 1
            continue
        enter = key in ("\n", "\r", curses.KEY_ENTER)
        if key not in (curses.KEY_LEFT, curses.KEY_RIGHT, "h", "l", " ") and not enter:
            continue
        message = ""
        direction = -1 if key in (curses.KEY_LEFT, "h") else 1
        if name == "connection":
            settings.connection = "Wi-Fi" if settings.connection == "USB" else "USB"
            if settings.connection == "Wi-Fi" and settings.endpoint:
                settings.serial = next((d.serial for d in devices if d.connection == "Wi-Fi"
                                        and d.serial == settings.endpoint), "")
            reset_device()
        elif name == "device" and options:
            if enter:
                settings.serial = pick_device(screen, options, settings.serial)
            else:
                old = next((i for i, (serial, _) in enumerate(options) if serial == settings.serial), 0)
                settings.serial = options[(old + direction) % len(options)][0]
        elif name == "endpoint":
            settings.endpoint = edit_endpoint(screen, settings.endpoint)
        elif name == "wifi_setup" and enter:
            fresh_devices, discovery_error = discover()
            usb_choices = [(d.serial, f"{d.model} · {d.serial}") for d in fresh_devices if d.connection == "USB"]
            if not usb_choices:
                message = discovery_error or "USB утас алга. Data кабель холбоод USB debugging зөвшөөрлөө батална уу."
                continue
            selected_usb = pick_device(screen, usb_choices, "")
            if not selected_usb:
                continue

            def progress(text):
                try:
                    h, w = screen.getmaxyx()
                    for y in (h - 5, h - 4):
                        put(screen, y, 4, " " * (w - 8), w - 8)
                    paragraph(screen, h - 5, 4, text, w - 8, limit=2, style=curses.color_pair(1))
                    screen.refresh()
                except curses.error:
                    pass

            try:
                wireless = setup_wifi_via_usb(selected_usb, fresh_devices, progress)
            except ValueError as exc:
                message = str(exc)
                continue
            saved = saved_wifi()
            devices = [d for d in fresh_devices if d.serial != wireless.serial] + [wireless]
            settings.connection, settings.serial, settings.endpoint = "Wi-Fi", wireless.serial, wireless.serial
            index = 1
            message = f"Wi-Fi холбогдлоо: {wireless.serial}. USB кабелиа салгаж болно."
        elif name == "pair" and enter:
            try:
                wireless = terminal_pairing(screen)
            except ValueError as exc:
                message = str(exc)
                continue
            if wireless is None:
                continue
            saved = saved_wifi()
            devices = [d for d in devices if d.serial != wireless.serial] + [wireless]
            settings.connection, settings.serial, settings.endpoint = "Wi-Fi", wireless.serial, wireless.serial
            index = 1
            message = f"Wi-Fi холбогдлоо: {wireless.serial}."
        elif name == "display":
            settings.display = not settings.display
        elif name == "control" and settings.display:
            settings.control = not settings.control
        elif name == "audio" and settings.display:
            settings.audio = 1 - settings.audio
        elif name == "quality" and settings.display:
            settings.quality = (settings.quality + direction) % len(QUALITIES)
        elif name == "run" and enter:
            try:
                target = prepare_target(settings, devices)
                model = next((device.model for device in devices if device.serial == settings.serial), "")
                identity = saved["identity"] if saved and settings.connection == "Wi-Fi" and saved["endpoint"] == target else ""
                last_session, created = start_session(sessions, target, {
                    "settings": asdict(settings), "target": target, "model": model, "identity": identity,
                })
                last_status = last_session.status()
                message = last_status if created else "Энэ утасны сесс ажиллаж байна. Давхар нээгээгүй."
            except (ValueError, OSError) as exc:
                message = str(exc)


def open_mirror(settings, target, model):
    session = PhoneSession(target, {"settings": asdict(settings), "target": target,
                                    "model": model, "verified": True})
    deadline = time.monotonic() + 12
    try:
        while time.monotonic() < deadline:
            code = session.process.poll()
            if code is not None:
                raise ValueError(session.status() if code else "Утасны дэлгэц нээгдэхээс өмнө scrcpy хаагдлаа.")
            if session.video_ready():
                return
            time.sleep(0.05)
        try:
            os.killpg(session.process.pid, signal.SIGTERM)
            session.process.wait(timeout=1)
        except subprocess.TimeoutExpired:
            try:
                os.killpg(session.process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            session.process.wait()
        except ProcessLookupError:
            pass
        raise ValueError("Утасны дэлгэцийн дүрс 12 секундэд ирсэнгүй. Холболтоо шалгаад дахин оролдоно уу.")
    finally:
        session.close_log()


def control_main(arguments):
    parser = argparse.ArgumentParser(prog="phone-control")
    actions = parser.add_subparsers(dest="action", required=True)
    status = actions.add_parser("status")
    status.add_argument("--json", action="store_true", required=True)
    actions.add_parser("discover")
    forget = actions.add_parser("forget")
    forget.add_argument("--endpoint", required=True)
    forget.add_argument("--identity", default="")
    run = actions.add_parser("run")
    run.add_argument("--connection", choices=("USB", "Wi-Fi"), required=True)
    run.add_argument("--serial", default="")
    run.add_argument("--endpoint", default="")
    run.add_argument("--identity", default="")
    for flag in ("display", "control"):
        run.add_argument(f"--{flag}", choices=("true", "false"), default="true")
    run.add_argument("--audio", type=int, choices=(0, 1), default=0)
    run.add_argument("--quality", type=int, choices=range(len(QUALITIES)), default=0)
    setup = actions.add_parser("setup-wifi")
    setup.add_argument("--serial", required=True)
    pair = actions.add_parser("pair")
    pair.add_argument("--pair-endpoint", required=True)
    pair.add_argument("--connect-endpoint", required=True)
    args = parser.parse_args(arguments)
    result = {"ok": True, "module": "phone", "action": args.action, "state": "success"}
    tools = {name: shutil.which(name) is not None for name in ("adb", "scrcpy", "pactl")}
    pairing_code = ""
    try:
        if args.action == "status":
            ready = tools["adb"] and tools["scrcpy"]
            result.update(state="ready" if ready else "degraded", health="pass" if ready else "warn",
                          tools=tools)
        elif args.action == "discover":
            devices, error = discover()
            result.update(devices=[asdict(device) for device in devices], tools=tools, discovery_error=error,
                          humanSummary="Device scan failed." if error else "Available phones updated.")
        elif args.action == "forget":
            forget_wifi(args.endpoint, args.identity)
            result["humanSummary"] = "Device removed from Saved devices."
        elif args.action == "run":
            settings = Settings(args.connection, args.serial, args.endpoint, args.display == "true",
                                args.control == "true", args.audio, args.quality)
            if settings.serial and settings.endpoint:
                raise ValueError("Утас эсвэл IP:портын аль нэгийг сонгоно уу.")
            if args.identity and (settings.connection != "Wi-Fi" or not settings.endpoint):
                raise ValueError("Утасны таних дугаарыг хадгалсан Wi-Fi хаягтай хамт ашиглана уу.")
            devices, error = discover() if settings.serial else ([], "")
            if error:
                raise ValueError(error)
            target = prepare_target(settings, devices)
            model = next((device.model for device in devices if device.serial == settings.serial), "")
            verify_target(settings, target)
            warning = ""
            if settings.connection == "Wi-Fi":
                if remember_target(target, model, expected_identity=args.identity) is None:
                    warning = " The current Wi-Fi address could not be saved."
            if settings.display:
                open_mirror(settings, target, model)
            summary = "Phone screen is ready." if settings.display else "ADB connection is ready."
            result.update(target=target, humanSummary=summary + warning)
        else:
            if args.action == "setup-wifi":
                devices, error = discover()
                if error:
                    raise ValueError(error)
                device = setup_wifi_via_usb(args.serial, devices)
            else:
                pairing_code = sys.stdin.readline(64).rstrip("\r\n")
                device = pair_wifi(args.pair_endpoint, args.connect_endpoint, pairing_code)
            result.update(device=asdict(device), humanSummary="Wi-Fi ADB connected.")
    except (OSError, ValueError, subprocess.SubprocessError) as exc:
        detail = str(exc)
        if re.fullmatch(r"[0-9]{6}", pairing_code):
            detail = detail.replace(pairing_code, "******")
        result.update(ok=False, state="error", technicalDetails=detail,
                      humanSummary=detail)
    history = saved_devices()
    result.update(saved_devices=history, saved_wifi=next(iter(history), None))
    print(json.dumps(result, ensure_ascii=False))
    return 0 if result["ok"] else 1



def main():
    if sys.argv[1:] == ["--help"] or sys.argv[1:] == ["-h"]:
        print("Usage: phone\nOpen the interactive Custom phone controls.")
        return 0
    if sys.argv[1:2] == ["--control"]:
        return control_main(sys.argv[2:])
    if len(sys.argv) == 3 and sys.argv[1] == "--worker":
        try:
            return worker(json.loads(sys.argv[2]))
        except (OSError, ValueError, subprocess.SubprocessError) as exc:
            print(f"phone: {exc}", file=sys.stderr)
            return 1
    if sys.argv[1:]:
        print("Usage: phone", file=sys.stderr)
        return 2
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        print("phone: Custom горимыг интерактив терминалд нээнэ үү.", file=sys.stderr)
        return 1
    locale.setlocale(locale.LC_ALL, "")
    sessions = {}
    try:
        curses.wrapper(custom_menu, sessions)
        return 0
    except KeyboardInterrupt:
        return 130
    except (OSError, ValueError, subprocess.SubprocessError, curses.error) as exc:
        print(f"phone: {exc}", file=sys.stderr)
        return 1
    finally:
        for session in sessions.values():
            session.close_log()


if __name__ == "__main__":
    sys.exit(main())
