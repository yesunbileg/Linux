import json
import importlib.machinery
import importlib.util
import os
import signal
from pathlib import Path
import subprocess
import tempfile
import time
import unittest

SCRIPT = Path(__file__).parents[1] / "scripts" / "capture-frozen-region"


class CaptureFrozenRegionTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix="frozen-shot-test-")
        self.root = Path(self.temp.name)
        self.bin = self.root / "bin"
        self.bin.mkdir()
        self.log = self.root / "events.jsonl"
        self.state = self.root / "layers-count"
        fake = self.bin / "fake-command"
        fake.write_text(r'''#!/usr/bin/env python3
import json, os, pathlib, signal, sys, time
name = pathlib.Path(sys.argv[0]).name
args = sys.argv[1:]
log = pathlib.Path(os.environ["TEST_LOG"])
def event(*values):
    with log.open("a") as f: f.write(json.dumps(values) + "\n")
def layers():
    state = pathlib.Path(os.environ["TEST_STATE"])
    count = int(state.read_text()) if state.exists() else 0
    count += 1
    state.write_text(str(count))
    visible = (os.environ.get("TEST_PICKER_ALREADY_OPEN") == "1" and count == 1 or count == 2 or os.environ.get("TEST_PICKER_STAYS") == "1" and count > 1) and os.environ.get("TEST_IPC_FAIL") != "1"
    return {"DP-1": {"levels": {"2": ([{"namespace": "caelestia-area-picker"}] if visible else [])}}}
if name == "hyprctl":
    if args[:2] == ["monitors", "-j"]:
        print(json.dumps([{"id": 0, "name": "DP-1", "scale": 1.5, "activeWorkspace": {"address":"1"}}]))
    elif args[:2] == ["clients", "-j"]:
        event("geometry-snapshot")
        print(json.dumps([{"mapped": True, "monitor": 0, "workspace": {"address":"1"}, "at":[12,24], "size":[640,480]}]))
    else:
        print(json.dumps(layers()))
elif name == "grim":
    event("grim", *args)
    pathlib.Path(args[-1]).write_bytes(b"png")
elif name == "qs" and args[:2] == ["--path", os.environ.get("TEST_QML_PATH")]:
    event("backdrop-start")
    def stop(*_):
        event("backdrop-stop")
        raise SystemExit(0)
    signal.signal(signal.SIGTERM, stop)
    print("FROZEN_BACKDROP_READY", flush=True)
    while True: time.sleep(.1)
elif name == "wl-copy":
    event("clipboard-write", *args)
elif name == "qs":
    event("picker-ipc", *args)
    directory = pathlib.Path(args[-1])
    if args[-2] == "openFrozenFrameClip":
        event("picker-snapshot", (directory / "DP-1.png").read_bytes().decode("ascii"),
              oct(directory.stat().st_mode & 0o777))
        event("picker-geometry", json.loads((directory / "windows.json").read_text()))
    raise SystemExit(7 if os.environ.get("TEST_IPC_FAIL") == "1" else 0)
''')
        fake.chmod(0o755)
        for name in ("hyprctl", "grim", "qs", "wl-copy"):
            (self.bin / name).symlink_to(fake)
        self.env = os.environ.copy()
        self.env.update({
            "PATH": f"{self.bin}:{os.environ['PATH']}",
            "TEST_LOG": str(self.log),
            "TEST_STATE": str(self.state),
            "TEST_QML_PATH": str(SCRIPT.parent / "frozen-screenshot"),
            "XDG_RUNTIME_DIR": str(self.root),
        })

    def tearDown(self):
        self.temp.cleanup()

    def run_capture(self, **extra):
        env = self.env | extra
        return subprocess.run([str(SCRIPT)], env=env, text=True, capture_output=True, timeout=5)

    def events(self):
        return [json.loads(line) for line in self.log.read_text().splitlines()]

    def test_snapshots_precede_backdrop_and_native_picker_and_cleans_up(self):
        result = self.run_capture()
        self.assertEqual(result.returncode, 0, result.stderr)
        events = self.events()
        tags = [event[0] for event in events]
        self.assertLess(tags.index("geometry-snapshot"), tags.index("grim"))
        self.assertLess(tags.index("grim"), tags.index("backdrop-start"))
        self.assertIn(["picker-geometry", {"DP-1": [{"at": [12,24], "size": [640,480]}]}], events)
        self.assertLess(tags.index("backdrop-start"), tags.index("picker-ipc"))
        self.assertEqual(tags[-1], "backdrop-stop")
        picker = next(event for event in events if event[0] == "picker-ipc")
        self.assertEqual(picker[:-1], ["picker-ipc", "-c", "caelestia", "ipc", "call", "picker", "openFrozenFrameClip"])
        self.assertIn(["picker-snapshot", "png", "0o700"], events)
        snapshot_dir = Path(picker[-1])
        self.assertTrue(snapshot_dir.name.startswith("yesko-frozen-shot-"))
        self.assertFalse(snapshot_dir.exists(), "private snapshots must be removed")

    def test_existing_native_picker_is_left_alone(self):
        result = self.run_capture(TEST_PICKER_ALREADY_OPEN="1")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertFalse(self.log.exists())

    def test_picker_ipc_error_still_terminates_own_backdrop(self):
        result = self.run_capture(TEST_IPC_FAIL="1")
        self.assertNotEqual(result.returncode, 0)
        tags = [event[0] for event in self.events()]
        self.assertIn("backdrop-start", tags)
        self.assertIn("backdrop-stop", tags)
        self.assertNotIn("slurp", tags)

    def test_sigterm_while_picker_is_open_still_cleans_backdrop(self):
        env = self.env | {"TEST_PICKER_STAYS": "1"}
        process = subprocess.Popen([str(SCRIPT)], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        try:
            deadline = time.monotonic() + 3
            while time.monotonic() < deadline:
                if self.log.exists() and any(event[0] == "picker-ipc" for event in self.events()):
                    break
                if process.poll() is not None:
                    self.fail("capture helper exited before opening picker")
                time.sleep(0.02)
            else:
                self.fail("capture helper did not open picker")
            process.send_signal(signal.SIGTERM)
            process.wait(timeout=3)
        finally:
            if process.poll() is None:
                process.kill()
                process.wait()
        tags = [event[0] for event in self.events()]
        self.assertIn("backdrop-stop", tags)
        self.assertNotIn("clipboard-write", tags)



class WindowGeometryTests(unittest.TestCase):
    def test_address_visibility_and_priority(self):
        loader = importlib.machinery.SourceFileLoader("capture_frozen", str(SCRIPT))
        spec = importlib.util.spec_from_loader(loader.name, loader)
        capture = importlib.util.module_from_spec(spec)
        loader.exec_module(capture)
        mons = [{"id":0,"name":"A","activeWorkspace":{"address":"2"},"specialWorkspace":{"address":"special:chatgpt"}},
                {"id":1,"name":"B","activeWorkspace":{"address":"name:work"}}]
        def win(ws, xy, **kw):
            return {"mapped":True,"hidden":False,"monitor":0,"workspace":{"address":ws},"at":xy,"size":[100,80]} | kw
        clients = [
            win("2",[0,0]), win("special:chatgpt",[1,1]),
            win("special:chatgpt",[2,2],floating=True),
            win("2",[3,3],pinned=True),
            win("special:chatgpt",[4,4],hidden=True),
            win("special:chatgpt",[5,5],mapped=False),
            win("name:work",[6,6],monitor=1),
            win("special:chatgpt",[7,7],size=[0,5]),
        ]
        got = capture.window_rects(mons, clients)
        self.assertEqual(got, {"A":[{"at":[3,3],"size":[100,80]},{"at":[2,2],"size":[100,80]},{"at":[1,1],"size":[100,80]}],
                               "B":[{"at":[6,6],"size":[100,80]}]})

if __name__ == "__main__":
    unittest.main()
