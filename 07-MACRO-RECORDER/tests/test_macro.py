import importlib.util
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

root = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('macro_backend_tests', root / 'lib/yesko_macro.py')
backend = importlib.util.module_from_spec(spec)
spec.loader.exec_module(backend)

class ComboTests(unittest.TestCase):
    def test_status_inspection_never_executes_combo_code(self):
        with tempfile.TemporaryDirectory() as raw:
            directory = Path(raw)
            marker = directory / 'executed'
            (directory / '0.py').write_text(f"from pathlib import Path\nPath({str(marker)!r}).write_text('unsafe if executed')\nNAME='My combo'\ndef run(): return 0\n")
            with patch.object(backend, 'COMBO_DIR', directory):
                info = backend.combo_info(0)
            self.assertTrue(info['saved'])
            self.assertEqual(info['name'], 'My combo')
            self.assertFalse(marker.exists())
    def test_invalid_combo_and_symlink_are_rejected(self):
        with tempfile.TemporaryDirectory() as raw:
            directory = Path(raw)
            (directory/'1.py').write_text('def run(argument): pass\n')
            (directory/'2.py').symlink_to(directory/'1.py')
            with patch.object(backend, 'COMBO_DIR', directory):
                for slot in [1, 2, 10]:
                    with self.assertRaises(ValueError): backend.combo_info(slot)
                self.assertFalse(backend.combo_info(3)['saved'])


if __name__ == "__main__":
    unittest.main()
