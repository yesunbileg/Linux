import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest


ROOT = Path(__file__).resolve().parents[1]


class OCRRegressions(unittest.TestCase):
    def test_tesseract_literal_quotes_do_not_swallow_tsv_rows(self):
        with tempfile.TemporaryDirectory() as directory:
            source, output = (Path(directory) / n for n in ("input.tsv", "output.txt"))
            source.write_text(
                "level\tpage_num\tblock_num\tpar_num\tline_num\tword_num\tleft"
                "\ttop\twidth\theight\tconf\ttext\n"
                '5\t1\t1\t1\t1\t1\t0\t0\t10\t10\t95\t"Hello\n'
                '5\t1\t1\t1\t1\t2\t10\t0\t10\t10\t95\tдэлхий"\n'
                "5\t1\t1\t1\t2\t1\t0\t15\t10\t10\t95\tNext\n",
                encoding="utf-8",
            )
            subprocess.run(
                [sys.executable, ROOT / "bin/tsv-to-text.py", "--min-confidence", "35", source, output],
                check=True,
            )
            self.assertEqual(output.read_text(encoding="utf-8"), '"Hello дэлхий"\nNext')

    def test_term_during_selection_stops_after_selector_and_cleans_lock(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            fake_bin, tessdata = root / "bin", root / "models"
            fake_bin.mkdir()
            tessdata.mkdir()
            stubs = {
                "qs": 'touch "$XDG_RUNTIME_DIR/selector"; while [[ ! -e "$XDG_RUNTIME_DIR/release" ]]; do sleep .02; done',
                "hyprctl": 'touch "$XDG_RUNTIME_DIR/after-picker"; echo "{}"',
                "tesseract": 'printf "eng\\nmon\\n"',
                "wl-copy": "exit 0",
                "notify-send": "exit 0",
            }
            for name, command in stubs.items():
                program = fake_bin / name
                program.write_text(f"#!/usr/bin/env bash\n{command}\n")
                program.chmod(0o700)
            lock = root / "screen-to-text.lock.d"
            env = {
                **os.environ,
                "HOME": directory,
                "XDG_RUNTIME_DIR": directory,
                "SCREEN_TO_TEXT_TESSDATA_DIR": str(tessdata),
                "SCREEN_TO_TEXT_SELECTION_TIMEOUT": "3",
                "PATH": f"{fake_bin}:{Path(sys.executable).parent}:{os.environ['PATH']}",
            }
            with subprocess.Popen(
                ["bash", ROOT / "bin/screen-to-text"], env=env, stderr=subprocess.PIPE
            ) as process:
                try:
                    deadline = time.monotonic() + 5
                    while not (root / "selector").exists() and time.monotonic() < deadline:
                        time.sleep(0.02)
                    self.assertTrue((root / "selector").exists())
                    process.terminate()
                    self.assertTrue(lock.is_dir())
                    (root / "release").touch()
                    _, error = process.communicate(timeout=5)
                    self.assertFalse((root / "after-picker").exists(), error)
                    self.assertEqual(process.returncode, 143)
                    self.assertFalse(lock.exists())
                finally:
                    (root / "release").touch()
                    if process.poll() is None:
                        process.kill()


if __name__ == "__main__":
    unittest.main()
