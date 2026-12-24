#!/usr/bin/env python3
"""On-demand runner for AI-authored local Python combos; no input recorder."""
from __future__ import annotations
import argparse
import ast
import fcntl
import json
import os
from pathlib import Path
import runpy
import sys
import subprocess

COMBO_DIR = Path(__file__).resolve().parents[1] / 'combos'


def combo_info(slot: int) -> dict:
    if slot not in range(10):
        raise ValueError('combo slot must be a digit from 0 to 9')
    path = COMBO_DIR / f'{slot}.py'
    info = dict(slot=slot, name=f'Combo {slot}', saved=False,
                shortcut=f'Alt+Caps+{slot}', path=str(path), error='')
    if not path.exists():
        return info
    if path.is_symlink() or not path.is_file():
        raise ValueError(f'Combo {slot} must be a regular local file')
    tree = ast.parse(path.read_text(encoding='utf-8'), filename=str(path))
    if not any(isinstance(node, ast.FunctionDef) and node.name == 'run' and
               not node.args.posonlyargs and not node.args.args and
               not node.args.kwonlyargs for node in tree.body):
        raise ValueError(f'Combo {slot} must define run() with no arguments')
    for node in tree.body:
        if isinstance(node, ast.Assign) and any(isinstance(t, ast.Name) and t.id == 'NAME' for t in node.targets):
            name = ast.literal_eval(node.value)
            if not isinstance(name, str) or not name.strip() or len(name) > 80:
                raise ValueError(f'Combo {slot} NAME must contain 1–80 characters')
            info['name'] = name.strip()
    info['saved'] = True
    return info


def main() -> int:
    parser = argparse.ArgumentParser(prog='yesko-macro')
    sub = parser.add_subparsers(dest='command', required=True)
    status = sub.add_parser('status')
    status.add_argument('--json', action='store_true')
    for command in ('play', 'check'):
        p = sub.add_parser(command)
        p.add_argument('--slot', type=int, required=True, choices=range(10))
    args = parser.parse_args()
    try:
        if args.command == 'status':
            slots = []
            for slot in range(10):
                try:
                    slots.append(combo_info(slot))
                except (ValueError, SyntaxError, OSError) as error:
                    slots.append(dict(slot=slot, name=f'Combo {slot}', saved=False,
                                      shortcut=f'Alt+Caps+{slot}', error=str(error)))
            print(json.dumps(dict(ok=True, module='macros', action='status', state='ready', slots=slots)))
            return 0
        info = combo_info(args.slot)
        if not info['saved']:
            raise ValueError(f'Combo {args.slot} has no saved code')
        if args.command == 'check':
            print(json.dumps(dict(ok=True, module='macros', action='check', state='ready', **info)))
            return 0
        runtime = Path(os.environ.get('XDG_RUNTIME_DIR', f'/run/user/{os.getuid()}'))
        # One foreground combo at a time; children launched by combo code may continue.
        with (runtime / 'yesko-code-combo.lock').open('a') as lock:
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError:
                raise ValueError('Another combo is already running')
            namespace = runpy.run_path(info['path'])
            result = namespace['run']()
            if result is not None and result != 0:
                raise ValueError(f'Combo {args.slot} returned {result}')
        return 0
    except Exception as error:
        if args.command == 'check':
            print(json.dumps(dict(ok=False, module='macros', action='check', state='failed', error=str(error))))
        else:
            print(f'yesko-macro: {error}', file=sys.stderr)
            try:
                subprocess.run(["notify-send", "Combo failed", str(error)], check=False)
            except OSError:
                pass
        return 1


if __name__ == '__main__':
    sys.exit(main())
