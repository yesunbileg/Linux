"""Explicit desktop test in a disposable terminal; requires /dev/uinput access.

Run manually, never as part of unattended unit tests. Restores temporary
snippets/configuration/focus; aborts if the user changes the focused window.
"""
import importlib.util
import json
import subprocess as sp
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("caps_live_backend", ROOT / "lib/yesko/hotkey.py")
hotkey = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = hotkey
spec.loader.exec_module(hotkey)


def read_state(command):
    return json.loads(sp.check_output(["hyprctl", "-j", command]))


def dispatch(code):
    sp.run(["hyprctl", "dispatch", code], check=True, stdout=sp.DEVNULL)


def locks():
    return {d["name"]: d["capsLock"] for d in read_state("devices")["keyboards"] if d["name"] != "yesko-caps-validation"}


def main():
    backend = hotkey.Backend(live=False)
    original_config = backend.config_file.read_bytes()
    initial_focus = read_state("activewindow")["address"]
    main_keyboard = next(d["name"] for d in read_state("devices")["keyboards"] if d["main"])
    initial_lock = locks()[main_keyboard]
    fixtures = {"caps-0": b"CAPS_NUMBER_TEST", "caps-shift-0": b"SHIFT_CAPS_NUMBER_TEST", "caps-shift-a": b"SHIFT_CAPS_LETTER_TEST"}
    for identifier in fixtures:
        if (backend.snippet_dir / (identifier + ".txt")).exists():
            raise RuntimeError(identifier + " is assigned; live test will not replace it")
    original_text = (backend.snippet_dir / "caps-a.txt").read_bytes()
    log = ROOT / "build/live-capture.bin"
    log.write_bytes(b"")
    capture = ROOT / "build/live-capture.py"
    capture.write_text('import os,sys,tty\ntty.setraw(0)\nsys.stdout.write("\\x1b[?2004h");sys.stdout.flush()\nf=open(sys.argv[1],"ab",buffering=0)\nwhile True:\n d=os.read(0,4096)\n if not d: break\n f.write(d)\n')
    device = None
    window = None
    expected = b""
    try:
        for identifier, text in fixtures.items():
            hotkey.atomic_write(backend.snippet_dir / (identifier + ".txt"), text)
        hotkey.atomic_write(backend.config_file, backend.generated_config())
        backend.live = True
        backend._reload_and_verify()
        sp.Popen(["kitty", "--title", "Caps-validation", "python3", str(capture), str(log)],
                 stdout=sp.DEVNULL, stderr=sp.DEVNULL)
        deadline = time.monotonic() + 8
        while time.monotonic() < deadline:
            window = next((w["address"] for w in read_state("clients") if w["class"] == "kitty" and w["title"] == "Caps-validation"), None)
            if window:
                break
            time.sleep(.1)
        if not window:
            raise RuntimeError("test window did not open")
        dispatch('hl.dsp.window.fullscreen({mode="fullscreen",action="set",window="address:' + window + '"})')
        dispatch('hl.dsp.focus({window="address:' + window + '"})')
        time.sleep(.3)
        device = sp.Popen([str(ROOT / "build/caps-input")], stdin=sp.PIPE, stdout=sp.PIPE, text=True)
        assert device.stdout.readline().strip() == "ready"

        def send(code, value):
            assert read_state("activewindow")["address"] == window, "focus changed; aborting input"
            device.stdin.write(f"{code} {value}\n")
            device.stdin.flush()
            assert device.stdout.readline().strip() == "sent"

        def tap(code):
            send(code, 1)
            send(code, 0)

        def wait_text(extra):
            nonlocal expected
            expected += extra
            deadline = time.monotonic() + 4
            while time.monotonic() < deadline and log.read_bytes().replace(b"\x1b[200~", b"").replace(b"\x1b[201~", b"") != expected:
                time.sleep(.05)
            actual = log.read_bytes().replace(b"\x1b[200~", b"").replace(b"\x1b[201~", b"")
            if actual != expected:
                print(sp.check_output(["hyprctl", "yesko-caps-debug"], text=True).strip(), flush=True)
            assert actual == expected, f"expected {len(expected)} bytes, got {len(actual)}"
            time.sleep(.7)

        def chord(code, shift=False):
            if shift:
                send(42, 1)
            send(58, 1)
            tap(code)
            send(58, 0)
            if shift:
                send(42, 0)

        tap(58)
        assert locks()[main_keyboard] != initial_lock, "lone Caps did not toggle"
        print("PASS: lone Caps toggles physical lock", flush=True)
        tap(30)
        wait_text(b"a" if initial_lock else b"A")
        for code, shift, text, name in [(30, False, original_text, "Caps+letter"),
                                       (30, True, fixtures["caps-shift-a"], "Shift+Caps+letter"),
                                       (11, False, fixtures["caps-0"], "Caps+number"),
                                       (11, True, fixtures["caps-shift-0"], "Shift+Caps+number")]:
            chord(code, shift)
            wait_text(text)
            assert locks()[main_keyboard] != initial_lock, name + " changed the lock"
            print("PASS:", name, "pastes exact text once; Caps state preserved", flush=True)
        tap(58)
        assert locks()[main_keyboard] == initial_lock, "second lone tap did not restore lock"
        print("PASS: second lone Caps restores physical lock", flush=True)
    finally:
        if device:
            if locks().get(main_keyboard) != initial_lock and window and read_state("activewindow")["address"] == window:
                device.stdin.write("58 1\n58 0\n")
                device.stdin.flush()
                time.sleep(.3)
            device.stdin.close()
            device.wait(timeout=3)
        for identifier in fixtures:
            (backend.snippet_dir / (identifier + ".txt")).unlink(missing_ok=True)
        hotkey.atomic_write(backend.config_file, original_config)
        sp.run(["hyprctl", "reload"], check=True, stdout=sp.DEVNULL)
        if window:
            dispatch('hl.dsp.window.close({window="address:' + window + '"})')
        dispatch('hl.dsp.focus({window="address:' + initial_focus + '"})')
        log.unlink(missing_ok=True)
        print("Restored temporary slots, focus and configuration", flush=True)


if __name__ == "__main__":
    main()
