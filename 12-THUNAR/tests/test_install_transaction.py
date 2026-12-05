"""Synthetic Thunar installer checks with a temporary HOME and no desktop."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

INSTALL = Path(__file__).resolve().parents[1] / "scripts/install.sh"


class InstallTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        self.bin = self.home / "bin"
        self.bin.mkdir()
        for name in ("thunar", "wl-copy"):
            stub = self.bin / name
            stub.write_text("#!/bin/sh\nexit 0\n")
            stub.chmod(0o755)
        self.env = dict(os.environ, HOME=str(self.home), PATH=f"{self.bin}:{os.environ['PATH']}")
        directory = self.home / ".config/Thunar"
        directory.mkdir(parents=True)
        self.uca = directory / "uca.xml"
        self.uca.write_text("<actions/>\n")
        self.accels = directory / "accels.scm"
        self.runtime = self.home / ".local/bin/thunar-copy-location"

    def run_install(self):
        return subprocess.run(["bash", INSTALL], env=self.env, text=True,
                              capture_output=True, timeout=10)

    def test_conflict_preserves_both_configs_and_runtime(self):
        original = '(gtk_accel_path "<Actions>/Other" "<Primary><Shift>c")\n'
        self.accels.write_text(original)
        result = self.run_install()
        self.assertNotEqual(result.returncode, 0)
        self.assertEqual(self.uca.read_text(), "<actions/>\n")
        self.assertEqual(self.accels.read_text(), original)
        self.assertFalse(self.runtime.exists())

    def test_second_config_replace_failure_rolls_back_first_config_and_runtime(self):
        self.accels.write_text("; original\n")
        self.runtime.parent.mkdir(parents=True)
        self.runtime.write_text("previous helper\n")
        (self.bin / "sitecustomize.py").write_text(
            "import os\n"
            "from pathlib import Path\n"
            "_replace = os.replace\n"
            "def fail_once(source, target):\n"
            "    if Path(target).name == 'accels.scm':\n"
            "        os.replace = _replace\n"
            "        raise OSError('synthetic second config failure')\n"
            "    return _replace(source, target)\n"
            "os.replace = fail_once\n"
        )
        self.env["PYTHONPATH"] = str(self.bin)
        result = self.run_install()
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn("synthetic second config failure", result.stderr)
        self.assertEqual(self.uca.read_text(), "<actions/>\n")
        self.assertEqual(self.accels.read_text(), "; original\n")
        self.assertEqual(self.runtime.read_text(), "previous helper\n")

    def test_success_applies_both_configs_and_retains_byte_exact_backups(self):
        original = "; legacy comment\n"
        self.accels.write_text(original)
        result = self.run_install()
        self.assertEqual(result.returncode, 0, (result.stdout, result.stderr))
        self.assertIn("Copy Location", self.uca.read_text())
        self.assertIn("<Primary><Shift>c", self.accels.read_text())
        self.assertIn(original.strip(), self.accels.read_text())
        self.assertTrue(os.access(self.runtime, os.X_OK))
        (uca_backup,) = (self.uca.parent / ".ycc-backups").glob("uca.xml.*")
        (accels_backup,) = (self.accels.parent / ".ycc-backups").glob("accels.scm.*")
        self.assertEqual(uca_backup.read_text(), "<actions/>\n")
        self.assertEqual(accels_backup.read_text(), original)
