"""Lid guard lifecycle tests. No real hardware, inhibitors or sleep requests."""
import importlib.util
from pathlib import Path
import unittest

MODULE = Path(__file__).with_name("keep_awake_lid.py")
if MODULE.exists():
    spec = importlib.util.spec_from_file_location("keep_awake_lid", MODULE)
    lid = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(lid)
else:
    lid = None


class Fixture:
    def __init__(self):
        self.levels = {"panel": 124, "keyboard": 1}
        self.held = 0
        self.events = []
        self.fail = set()

    def acquire(self):
        self.held += 1
        self.events.append(("acquire",))
        return 17

    def release(self, lease):
        assert lease == 17
        self.held -= 1
        self.events.append(("release",))

    def read(self, name):
        return self.levels[name]

    def write(self, name, value):
        if (name, value) in self.fail:
            raise OSError("test device busy")
        self.levels[name] = value
        self.events.append((name, value))


class LidGuardTests(unittest.TestCase):
    def setUp(self):
        self.assertIsNotNone(lid, "timer-scoped lid helper not implemented")
        self.hw = Fixture()
        self.guard = lid.Guard(self.hw, tuple(self.hw.levels), lambda msg: None)

    def test_inactive_timer_does_nothing_even_if_lid_is_closed(self):
        self.assertFalse(self.guard.sync(False, True))
        self.assertEqual(self.hw.events, [])

    def test_open_timer_only_inhibits_then_closing_dims_both_once(self):
        self.assertTrue(self.guard.sync(True, False))
        self.assertEqual(self.hw.events, [("acquire",)])
        self.guard.sync(True, True)
        self.guard.sync(True, True)
        self.assertEqual(self.hw.events, [("acquire",), ("panel", 0), ("keyboard", 0)])
        self.assertEqual(self.hw.held, 1)

    def test_reopening_restores_exact_levels_and_allows_new_user_level(self):
        self.guard.sync(True, True)
        self.guard.sync(True, False)
        self.assertEqual(self.hw.levels, {"panel": 124, "keyboard": 1})
        self.assertEqual(self.hw.held, 1)
        self.hw.levels["panel"] = 72
        self.guard.sync(True, True)
        self.guard.sync(True, False)
        self.assertEqual(self.hw.levels, {"panel": 72, "keyboard": 1})

    def test_cancel_or_deadline_restores_and_releases_without_sleep_call(self):
        self.guard.sync(True, True)
        self.assertFalse(self.guard.sync(False, True))
        self.guard.stop()
        self.assertEqual(self.hw.held, 0)
        self.assertEqual(self.hw.levels, {"panel": 124, "keyboard": 1})
        self.assertEqual(self.hw.events.count(("release",)), 1)

    def test_already_dark_stays_dark(self):
        self.hw.levels["keyboard"] = 0
        self.guard.sync(True, True)
        self.guard.stop()
        self.assertEqual(self.hw.levels["keyboard"], 0)

    def test_partial_dim_failure_restores_and_releases(self):
        self.hw.fail.add(("keyboard", 0))
        with self.assertRaises(OSError):
            self.guard.sync(True, True)
        self.assertEqual(self.hw.levels, {"panel": 124, "keyboard": 1})
        self.assertEqual(self.hw.held, 0)

    def test_failed_inhibit_never_dims(self):
        def denied():
            raise PermissionError("not authorized")
        self.hw.acquire = denied
        with self.assertRaises(PermissionError):
            self.guard.sync(True, True)
        self.assertEqual(self.hw.events, [])
        self.assertEqual(self.hw.levels, {"panel": 124, "keyboard": 1})


if __name__ == "__main__":
    unittest.main()
