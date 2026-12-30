#!/usr/bin/env python3
"""YCOPY regressions using isolated PTYs and an in-memory clipboard recorder."""

import errno
import importlib.util
import json
import os
from pathlib import Path
import select
import signal
import sys
import tempfile
import time
from types import SimpleNamespace
import unittest
from unittest import mock


sys.dont_write_bytecode = True
SOURCE = Path(os.environ.get(
    "YESKO_TEST_AUTO_COPY_SOURCE",
    str(Path(__file__).resolve().parents[1] / "lib/yesko-auto-copy-shell.py"),
))
SPEC = importlib.util.spec_from_file_location("ycopy_under_test", SOURCE)
ycopy = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(ycopy)


class IsolatedShell:
    """Exercise the actual relay; the child cannot access a real clipboard."""

    def __enter__(self):
        self.directory = tempfile.TemporaryDirectory(prefix="ycopy-test-")
        self.copy_fd, copy_writer = os.pipe()
        self.pid, self.terminal_fd = os.forkpty()
        if self.pid == 0:
            os.close(self.copy_fd)
            os.environ.clear()
            os.environ.update({
                "HOME": self.directory.name,
                "PATH": "/usr/bin:/bin",
                "TERM": "xterm-256color",
                "LC_ALL": "C.UTF-8",
                "PS1": "YCOPY_TEST> ",
            })

            class RecordedClipboard:
                def __init__(self, _terminal_fd):
                    pass

                def copy(self, data):
                    payload = json.dumps(data.decode("utf-8")).encode() + b"\n"
                    ycopy.write_all(copy_writer, payload)
                    return True

            ycopy.Clipboard = RecordedClipboard
            try:
                result = ycopy.run_shell()
            except BaseException:
                import traceback
                traceback.print_exc()
                result = 1
            os._exit(result)

        os.close(copy_writer)
        self.buffers = {self.terminal_fd: b"", self.copy_fd: b""}
        self.open_fds = set(self.buffers)
        for fd in self.open_fds:
            os.set_blocking(fd, False)
        try:
            self.wait_output(b"YCOPY_TEST> ")
        except BaseException:
            self.__exit__(None, None, None)
            raise
        return self

    def pump(self):
        ready, _, _ = select.select(list(self.open_fds), [], [], 0.05)
        for fd in ready:
            try:
                chunk = os.read(fd, 65536)
            except OSError as error:
                if error.errno != errno.EIO:
                    raise
                chunk = b""
            if chunk:
                self.buffers[fd] += chunk
            else:
                self.open_fds.discard(fd)

    def take_until(self, fd, marker):
        deadline = time.monotonic() + 5
        while marker not in self.buffers[fd]:
            if fd not in self.open_fds or time.monotonic() >= deadline:
                raise AssertionError(
                    f"Missing {marker!r}; terminal: {self.buffers[self.terminal_fd]!r}"
                )
            self.pump()
        end = self.buffers[fd].index(marker) + len(marker)
        result, self.buffers[fd] = self.buffers[fd][:end], self.buffers[fd][end:]
        return result

    def wait_output(self, marker):
        return self.take_until(self.terminal_fd, marker)

    def send(self, data):
        ycopy.write_all(self.terminal_fd, data)

    def next_copy(self):
        return json.loads(self.take_until(self.copy_fd, b"\n"))

    def __exit__(self, *_exception):
        try:
            self.send(b"exit\n")
            for sig in (None, signal.SIGTERM, signal.SIGKILL):
                if sig is not None:
                    os.kill(self.pid, sig)
                deadline = time.monotonic() + 2
                while time.monotonic() < deadline:
                    if os.waitpid(self.pid, os.WNOHANG)[0]:
                        return
                    self.pump()
            os.waitpid(self.pid, 0)
        finally:
            os.close(self.terminal_fd)
            os.close(self.copy_fd)
            self.directory.cleanup()


class AutoCopyTests(unittest.TestCase):
    def test_empty_output_copies_fallback_and_prompt(self):
        with IsolatedShell() as shell:
            shell.send(b"true\n")
            self.assertEqual(shell.next_copy(), "No output\nYCOPY_TEST> ")
            shell.wait_output(b"NO OUTPUT")
            shell.wait_output(b"fallback text")

    def test_bracketed_multiline_paste_is_copied_as_one_command(self):
        with IsolatedShell() as shell:
            shell.send(
                b"\x1b[200~"
                b"printf 'ONE\\n'\n"
                b"printf 'TWO\\n'\n"
                b"printf 'THREE\\n'"
                b"\x1b[201~\r"
            )
            self.assertEqual(
                shell.next_copy(), "ONE\nTWO\nTHREE\nYCOPY_TEST> "
            )

    def test_long_typeahead_does_not_mix_with_running_command_output(self):
        with IsolatedShell() as shell:
            shell.send(b"printf 'START\\n'; sleep .3; printf 'END\\n'\n")
            shell.wait_output(b"\x1b]133;C\x07")
            shell.wait_output(b"START\r\n")
            payload = b"x" * 3500
            shell.send(b"printf '%s\\n' '" + payload + b"'\n")
            self.assertEqual(shell.next_copy(), "START\nEND\nYCOPY_TEST> ")
            self.assertEqual(shell.next_copy(), payload.decode() + "\nYCOPY_TEST> ")

    def test_long_chain_heredoc_and_large_output(self):
        with IsolatedShell() as shell:
            payload = b"z" * 1800
            shell.send(b"\x1b[200~printf '%s\\n' '" + payload
                       + b"' && printf 'CHAIN\\n'\n"
                       + b"python3 - <<'EOF'\n"
                       + b"for i in range(12000): print(f'LINE {i:05d} ' + 'a' * 80)\n"
                       + b"EOF\nprintf 'STDERR\\n' >&2\nprintf 'LAST\\n'"
                       + b"\x1b[201~\r")
            expected = (payload.decode() + "\nCHAIN\n"
                        + "".join(f"LINE {i:05d} " + "a" * 80 + "\n"
                                  for i in range(12000))
                        + "STDERR\nLAST\nYCOPY_TEST> ")
            self.assertEqual(shell.next_copy(), expected)

    def test_ambiguous_echo_preserves_output(self):
        parser = ycopy.OutputParser("test", -1, None)
        parser.echo_lines = [(0, b"same\r\n")]
        raw = b"same\r\nsame\r\n"
        self.assertEqual(parser.without_input_echo(raw), raw)
        parser.echo_lines = [(0, b"same\r\n"), (0, b"ame\r\n")]
        raw = b"same\r\n"
        self.assertEqual(parser.without_input_echo(raw), raw)

    def test_command_input_and_following_command_are_copied(self):
        with IsolatedShell() as shell:
            shell.send(
                b"IFS= read -r -t 3 -p 'INPUT_READY>' reply; "
                b"printf 'REPLY:%s\\n' \"$reply\"\n"
            )
            # Wait past command echo and PS0, so input reaches an active capture.
            shell.wait_output(b"\x1b]133;C\x07")
            shell.wait_output(b"INPUT_READY>")
            shell.send(b"hello\n")
            copied = shell.next_copy()
            self.assertIn("REPLY:hello\n", copied)
            self.assertTrue(copied.endswith("YCOPY_TEST> "))
            shell.wait_output(b"YCOPY_TEST> ")
            shell.send(b"printf 'NEXT_COMMAND\\n'\n")
            self.assertEqual(shell.next_copy(), "NEXT_COMMAND\nYCOPY_TEST> ")

    def test_terminal_response_does_not_cancel_copy(self):
        with IsolatedShell() as shell:
            shell.send(
                b"IFS= read -r -s -t 3 -d R -p $'\\e[6n' reply; "
                b"if [[ $reply == $'\\e[12;34' ]]; then "
                b"printf 'DSR_RECEIVED\\n'; else printf 'WRONG_DSR\\n'; fi\n"
            )
            shell.wait_output(b"\x1b]133;C\x07")
            shell.wait_output(b"\x1b[6n")
            shell.send(b"\x1b[12;34R")
            self.assertEqual(shell.next_copy(), "DSR_RECEIVED\nYCOPY_TEST> ")

    def test_intentional_skips_recover_for_the_next_command(self):
        cases = {
            "cancel": (b"partial\r\n", 130),
            "alternate_screen": (b"\x1b[?1049hUI\x1b[?1049l", 0),
            "graphics": (b"\x1b_Ga=q\x1b\\", 0),
            "binary": (b"text\x00\xff", 0),
            "overflow": (b"x" * 65, 0),
        }
        for name, (body, status) in cases.items():
            with self.subTest(name=name), mock.patch.object(ycopy, "write_all"), \
                    mock.patch.object(ycopy, "MAX_CAPTURE_BYTES", 64):
                copied = []
                parser = ycopy.OutputParser(
                    "test-token", -1, SimpleNamespace(copy=copied.append)
                )
                parser.feed(parser.begin + body + parser.end_prefix
                            + str(status).encode() + b"\x07PROMPT"
                            + parser.prompt_end)
                self.assertEqual(copied, [])
                parser.feed(parser.begin + b"NEXT\r\n"
                            + parser.end_prefix + b"0\x07PROMPT"
                            + parser.prompt_end)
                self.assertEqual(copied, [b"NEXT\nPROMPT"])


class ClipboardTests(unittest.TestCase):
    def test_kitty_auto_uses_wayland_clipboard_before_osc52(self):
        with mock.patch.dict(os.environ, {
            "TERM": "xterm-kitty",
            "KITTY_WINDOW_ID": "1",
        }, clear=True), mock.patch.object(
            ycopy.shutil, "which", side_effect=lambda name: "/usr/bin/wl-copy"
            if name == "wl-copy" else None
        ), mock.patch.object(
            ycopy.subprocess, "run", return_value=SimpleNamespace(returncode=0)
        ) as run, mock.patch.object(ycopy.Clipboard, "_copy_osc52") as osc52:
            clipboard = ycopy.Clipboard(-1)
            self.assertTrue(clipboard.copy(b"copied text\n"))

        self.assertEqual(run.call_args.args[0][0], "wl-copy")
        osc52.assert_not_called()


class CopyNoticeTests(unittest.TestCase):
    def test_notice_precedes_prompt_without_entering_the_clipboard(self):
        copied = []
        with mock.patch.object(ycopy, "write_all") as write:
            parser = ycopy.OutputParser(
                "test-token", -1,
                SimpleNamespace(copy=lambda data: copied.append(data) or True),
            )
            parser.feed(
                parser.begin + b"first\r\nsecond" + parser.end_prefix
                + b"0\x07PROMPT" + parser.prompt_end
            )

        self.assertEqual(copied, [b"first\nsecondPROMPT"])
        notice = write.call_args_list[-2].args[1]
        self.assertTrue(notice.startswith(b"\r\n"))
        self.assertIn(
            "╭─ 󰆏  COPIED ─────────────────────────╮\r\n"
            "     ╰─ 2 lines · 18 B · prompt included".encode(),
            ycopy.strip_escape_sequences(notice),
        )
        self.assertEqual(write.call_args_list[-1].args[1], b"PROMPT")


if __name__ == "__main__":
    unittest.main(verbosity=2)
