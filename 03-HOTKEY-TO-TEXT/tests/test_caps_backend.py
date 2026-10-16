import importlib.util
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("caps_test_hotkey", ROOT / "lib/yesko/hotkey.py")
hotkey = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = hotkey
spec.loader.exec_module(hotkey)


class CapsBackendTests(unittest.TestCase):
    def test_layers_numbers_without_alt_bindings_or_text_rewriting(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            backend = hotkey.Backend(root / "snippets", root / "text.lua", Path("/usr/bin/true"), live=False)
            backend.save(None, "B", "existing")
            for key in ("Alt+Caps+A", "Alt+Caps+Q", "Alt+Caps+Y", "Alt+C", "Alt+D"):
                saved = backend.save(None, key, "line one\nline two")
                self.assertEqual(saved.text, "line one\nline two")
                self.assertEqual(hotkey.id_to_key(saved.hotkey_id), saved.key)
            self.assertEqual(len(backend.load_entries()), 6)
            lua = backend.config_file.read_text()
            self.assertNotIn('ALT + A', lua)
            self.assertTrue(all(f'[\"alt-{slot}\"]' in lua for slot in range(10)))
            self.assertIn('["alt-0"]', lua)
            self.assertIn('["alt-caps-0"]', lua)
            self.assertIn('hl.plugin.load(', lua)
            with self.assertRaises(hotkey.HotkeyError):
                backend.save(None, "1", "reserved for history")
            with self.assertRaises(hotkey.HotkeyError):
                backend.save(None, "Alt+Caps+A", "duplicate")
            backend.save("alt-caps-a", "Alt+Caps+C", "updated")
            self.assertFalse((backend.snippet_dir / "alt-caps-a.txt").exists())
            backend.delete("alt-caps-c")
            self.assertEqual((backend.snippet_dir / "alt-b.txt").read_text(), "existing")

    def test_failure_rolls_back_both_layers_and_configuration(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            backend = hotkey.Backend(root / "snippets", root / "text.lua", Path("/usr/bin/true"), live=False)
            backend.save(None, "Alt+Caps+A", "original")
            before = backend.config_file.read_bytes()
            def fail():
                raise hotkey.HotkeyError("reload failed")
            backend._reload_and_verify = fail
            with self.assertRaises(hotkey.HotkeyError):
                backend.save("alt-caps-a", "Alt+Caps+B", "new")
            self.assertEqual((backend.snippet_dir / "alt-caps-a.txt").read_text(), "original")
            self.assertFalse((backend.snippet_dir / "alt-caps-b.txt").exists())
            self.assertEqual(backend.config_file.read_bytes(), before)

    def test_invalid_ids_and_caps_function_keys_are_rejected(self):
        for key in ("Caps+F1", "Shift+Caps+F12", "Caps+!", "Ctrl+Caps+A", "Caps+A"):
            with self.assertRaises(hotkey.HotkeyError):
                hotkey.normalize_key(key)
        with tempfile.TemporaryDirectory() as temp:
            backend = hotkey.Backend(Path(temp), Path(temp) / "text.lua", live=False)
            for invalid in ("../../elsewhere", "caps-f1", "caps-shift-f12"):
                with self.assertRaises(hotkey.HotkeyError):
                    backend.delete(invalid)


if __name__ == "__main__":
    unittest.main()
