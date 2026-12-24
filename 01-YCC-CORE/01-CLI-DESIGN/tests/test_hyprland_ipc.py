#!/usr/bin/env python3
"""Exercise native Hyprland IPC without dispatching into the live desktop."""

from __future__ import annotations

import os
import socket
import subprocess
import tempfile
import threading
import time
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
WORKSPACE = ROOT.parent
BUILD = WORKSPACE / "04-YESKO-RUNTIME" / "scripts" / "build-hyprland-ipc"
CLIENT = WORKSPACE / "04-YESKO-RUNTIME" / "bin" / "yesko-hypr-ipc"

subprocess.run([str(BUILD)], check=True)


class MockHyprland:
    def __init__(self, path: Path, responses: list[str | None]) -> None:
        self.path = path
        self.responses = responses
        self.requests: list[str] = []
        self.error: BaseException | None = None
        self.ready = threading.Event()
        self.thread = threading.Thread(target=self._serve, daemon=True)

    def _serve(self) -> None:
        try:
            self.path.parent.mkdir(parents=True, exist_ok=True)
            with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as server:
                server.bind(str(self.path))
                server.listen()
                server.settimeout(2)
                self.ready.set()
                for response in self.responses:
                    connection, _ = server.accept()
                    with connection:
                        request = bytearray()
                        while True:
                            chunk = connection.recv(4096)
                            if not chunk:
                                break
                            request.extend(chunk)
                        self.requests.append(request.decode())
                        if response is None:
                            time.sleep(0.15)
                        else:
                            connection.sendall(response.encode())
        except BaseException as error:  # propagate server failures to the test
            self.error = error
            self.ready.set()

    def __enter__(self) -> MockHyprland:
        self.thread.start()
        if not self.ready.wait(timeout=2):
            raise AssertionError("Mock Hyprland socket did not start")
        if self.error is not None:
            raise self.error
        return self

    def __exit__(self, *_args: object) -> None:
        self.thread.join(timeout=3)
        if self.thread.is_alive():
            raise AssertionError("Mock Hyprland socket did not finish")
        if self.error is not None:
            raise self.error


def environment(
    runtime: Path,
    signature: str = "current",
    provider: str = "lua",
) -> dict[str, str]:
    cache = runtime / "yesko" / "hyprland-session.env"
    cache.parent.mkdir(parents=True, exist_ok=True)
    cache.write_text(
        f"HYPRLAND_INSTANCE_SIGNATURE={signature}\n"
        f"WAYLAND_DISPLAY=wayland-test\n"
        f"YESKO_HYPRLAND_CONFIG_PROVIDER={provider}\n",
        encoding="utf-8",
    )
    result = os.environ.copy()
    result["XDG_RUNTIME_DIR"] = str(runtime)
    result.pop("YESKO_HYPRLAND_SOCKET", None)
    result.pop("YESKO_HYPRLAND_ENV_FILE", None)
    return result


def run_client(
    runtime: Path,
    *args: str,
    extra_env: dict[str, str] | None = None,
    provider: str = "lua",
):
    env = environment(runtime, provider=provider)
    env.update(extra_env or {})
    return subprocess.run(
        [str(CLIENT), *args],
        check=False,
        stdout=subprocess.PIPE,
        stderr=subprocess.STDOUT,
        text=True,
        env=env,
        timeout=2,
    )


with tempfile.TemporaryDirectory(prefix="yesko-ipc-test.") as directory:
    runtime = Path(directory)
    socket_path = runtime / "hypr" / "current" / ".socket.sock"

    with MockHyprland(
        socket_path,
        ["class: kitty\n"],
    ) as server:
        result = run_client(
            runtime,
            "probe",
            extra_env={
                "HYPRLAND_INSTANCE_SIGNATURE": "stale",
                "WAYLAND_DISPLAY": "wayland-old",
            },
        )
    assert result.returncode == 0, result.stdout
    assert "active class: kitty" in result.stdout
    assert server.requests == ["/activewindow"]

with tempfile.TemporaryDirectory(prefix="yesko-ipc-lua.") as directory:
    runtime = Path(directory)
    socket_path = runtime / "hypr" / "current" / ".socket.sock"
    with MockHyprland(
        socket_path,
        ["class: foot\n", "ok"],
    ) as server:
        result = run_client(
            runtime,
            "action",
            "copy",
            extra_env={
                "HYPRLAND_INSTANCE_SIGNATURE": "current",
                "WAYLAND_DISPLAY": "wayland-test",
            },
        )
    assert result.returncode == 0, result.stdout
    assert server.requests == [
        "/activewindow",
        '/dispatch hl.dsp.send_shortcut({ mods = "CTRL SHIFT", key = "code:54" })',
    ]

with tempfile.TemporaryDirectory(prefix="yesko-ipc-plain.") as directory:
    runtime = Path(directory)
    socket_path = runtime / "hypr" / "current" / ".socket.sock"
    with MockHyprland(socket_path, ["ok"]) as server:
        result = run_client(runtime, "action", "enter", provider="plain")
    assert result.returncode == 0, result.stdout
    assert server.requests == [
        "/dispatch sendshortcut , Return, activewindow",
    ]

with tempfile.TemporaryDirectory(prefix="yesko-ipc-dispatch-timeout.") as directory:
    runtime = Path(directory)
    socket_path = runtime / "hypr" / "current" / ".socket.sock"
    with MockHyprland(
        socket_path,
        ["class: kitty\n", None],
    ) as server:
        result = run_client(runtime, "action", "paste")
    assert result.returncode == 0, result.stdout
    assert server.requests == [
        "/activewindow",
        '/dispatch hl.dsp.send_shortcut({ mods = "CTRL SHIFT", key = "code:55" })',
    ]

with tempfile.TemporaryDirectory(prefix="yesko-ipc-retry.") as directory:
    runtime = Path(directory)
    socket_path = runtime / "hypr" / "current" / ".socket.sock"
    started = time.monotonic()
    with MockHyprland(
        socket_path,
        [None, "class: kitty\n", "ok"],
    ) as server:
        result = run_client(runtime, "action", "paste")
    elapsed = time.monotonic() - started
    assert result.returncode == 0, result.stdout
    assert server.requests == [
        "/activewindow",
        "/activewindow",
        '/dispatch hl.dsp.send_shortcut({ mods = "CTRL SHIFT", key = "code:55" })',
    ]
    assert elapsed < 1.0

with tempfile.TemporaryDirectory(prefix="yesko-ipc-target.") as directory:
    runtime = Path(directory)
    socket_path = runtime / "hypr/current/.socket.sock"
    with MockHyprland(socket_path, ["Window abcd -> fixture\n\tclass: kitty\n", "ok"]) as server:
        result = run_client(runtime, "action", "paste", extra_env={
            "YESKO_HOTKEY_TARGET": "0xabcd",
        })
    assert result.returncode == 0, result.stdout
    assert server.requests == [
        "/activewindow",
        '/dispatch hl.dsp.send_shortcut({ mods = "CTRL SHIFT", key = "code:55", window = "address:0xabcd" })',
    ]

print("PASS: native Hyprland IPC retries only before dispatch and never double-sends")
