"""Exercise the actual native client against a private Wayland protocol server."""
import concurrent.futures
import os
from pathlib import Path
import select
import shutil
import subprocess
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[1]

class NativeSnapshot(unittest.TestCase):
    def test_x11_targets_and_fail_closed(self):
        for exe in ("pkg-config", "wayland-scanner", "cc", "c++"):
            if not shutil.which(exe):
                self.skipTest(f"missing {exe}")
        deps = ["wayland-client", "wayland-server", "libcrypto", "wayland-protocols"]
        if subprocess.run(["pkg-config", "--exists", *deps]).returncode:
            self.skipTest("native Wayland build dependencies missing")
        xml = Path(subprocess.check_output(["pkg-config","--variable=pkgdatadir","wayland-protocols"],text=True).strip()) / "staging/ext-data-control/ext-data-control-v1.xml"
        if not xml.is_file():
            self.skipTest("ext-data-control protocol missing")
        with tempfile.TemporaryDirectory() as directory:
            d = Path(directory)
            def run(*args):
                subprocess.run([str(x) for x in args], check=True, timeout=30)
            def flags(*args):
                return subprocess.check_output(["pkg-config", *args],text=True).split()
            run("wayland-scanner","server-header",xml,d/"server.h")
            run("wayland-scanner","client-header",xml,d/"ext-data-control-client.h")
            run("wayland-scanner","private-code",xml,d/"protocol.c")
            run("cc","-c",d/"protocol.c","-o",d/"protocol.o")
            run("cc","-std=c11","-Wall","-Wextra","-Werror","-I"+str(d),
                ROOT/"tests/clipboard_snapshot_server.c",d/"protocol.o",*flags("--libs","wayland-server"),"-o",d/"server")
            run("c++","-std=c++23","-O2","-Wall","-Wextra","-Werror","-I"+str(d),
                ROOT/"src/clipboard_transaction.cpp",d/"protocol.o",*flags("--libs","wayland-client","libcrypto"),"-o",d/"client")
            cases = {
                "legacy": (0, "5 readable targets"),
                "healthy": (0, "6 readable targets"),
                "rich-good": (0, "8 readable targets"),
                "rich": (67, "snapshot failed"),
                "mismatch": (67, "snapshot failed"),
                "partial": (67, "snapshot failed"),
            }
            def exercise(mode):
                runtime = d/mode
                runtime.mkdir(mode=0o700)
                env = {**os.environ,"XDG_RUNTIME_DIR":str(runtime),"WAYLAND_DISPLAY":"fixture"}
                env.pop("WAYLAND_SOCKET", None)
                with subprocess.Popen([str(d/"server"),mode],env=env,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True) as server:
                    try:
                        if not select.select([server.stdout],[],[],3)[0] or server.stdout.readline().strip()!="ready":
                            raise AssertionError(f"fixture {mode} failed startup")
                        start=time.monotonic()
                        result=subprocess.run([str(d/"client"),"--check-snapshot"],env=env,capture_output=True,text=True,timeout=8)
                        elapsed=time.monotonic()-start
                        return mode,result,elapsed
                    finally:
                        server.terminate()
                        server.communicate(timeout=3)
            with concurrent.futures.ThreadPoolExecutor(max_workers=len(cases)) as pool:
                for mode,result,elapsed in pool.map(exercise,cases):
                    with self.subTest(mode=mode):
                        code,marker=cases[mode]
                        self.assertEqual(result.returncode,code,result.stderr)
                        self.assertIn(marker,result.stderr)
                        if mode=="legacy":
                            self.assertIn("omitted unresponsive X11 COMPOUND_TEXT",result.stderr)
                            self.assertIn("omitted X11 SAVE_TARGETS",result.stderr)
                            self.assertLess(elapsed,2.0)
                        if mode in ("rich","rich-good","mismatch","partial"):
                            self.assertNotIn("omitted unresponsive",result.stderr)

if __name__=="__main__":
    unittest.main()
