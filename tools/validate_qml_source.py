#!/usr/bin/env python3
"""Lightweight QML lexical validation used when qmllint is unavailable."""
from __future__ import annotations

import argparse
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def strip_literals_and_comments(text: str) -> str:
    out: list[str] = []
    i = 0
    state = "code"
    quote = ""
    while i < len(text):
        ch = text[i]
        nxt = text[i + 1] if i + 1 < len(text) else ""
        if state == "code":
            if ch in {'"', "'", '`'}:
                state, quote = "string", ch
                out.append(" ")
            elif ch == "/" and nxt == "/":
                state = "line_comment"
                out.extend("  ")
                i += 1
            elif ch == "/" and nxt == "*":
                state = "block_comment"
                out.extend("  ")
                i += 1
            else:
                out.append(ch)
        elif state == "string":
            if ch == "\\":
                out.append(" ")
                if i + 1 < len(text):
                    out.append(" ")
                    i += 1
            elif ch == quote:
                state = "code"
                out.append(" ")
            else:
                out.append("\n" if ch == "\n" else " ")
        elif state == "line_comment":
            if ch == "\n":
                state = "code"
                out.append("\n")
            else:
                out.append(" ")
        else:
            if ch == "*" and nxt == "/":
                state = "code"
                out.extend("  ")
                i += 1
            else:
                out.append("\n" if ch == "\n" else " ")
        i += 1
    if state in {"string", "block_comment"}:
        raise ValueError(f"unterminated {state}")
    return "".join(out)


def validate(path: Path) -> list[str]:
    errors: list[str] = []
    try:
        clean = strip_literals_and_comments(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, ValueError) as exc:
        return [f"{path}: {exc}"]
    pairs = {')': '(', ']': '[', '}': '{'}
    stack: list[tuple[str, int]] = []
    line = 1
    for ch in clean:
        if ch == "\n":
            line += 1
        elif ch in "([{":
            stack.append((ch, line))
        elif ch in pairs:
            if not stack or stack[-1][0] != pairs[ch]:
                errors.append(f"{path}:{line}: unexpected {ch}")
                break
            stack.pop()
    for ch, start_line in reversed(stack):
        errors.append(f"{path}:{start_line}: unclosed {ch}")
    return errors


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("paths", nargs="*", type=Path)
    args = parser.parse_args()
    paths = args.paths or sorted((ROOT / "qml/yesko").rglob("*.qml"))
    errors = [error for path in paths for error in validate(path)]
    if errors:
        print("\n".join(errors))
        return 1
    print(f"validated {len(paths)} QML files")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
