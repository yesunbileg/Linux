"""Command-line JSON contract for QML and regression tests."""

from __future__ import annotations

import argparse
import json
import sys
from typing import Any

from .core import ControlError, action, backup_list, normalize_ui_payload, snapshot, status, stream_task
from .update import create_snapshot, preflight, reapply, rollback, run_update


def _params(values: list[str]) -> dict[str, str]:
    result: dict[str, str] = {}
    for value in values:
        if "=" not in value:
            raise ControlError("parameters must use key=value")
        key, item = value.split("=", 1)
        if not key or key in result:
            raise ControlError("parameter names must be unique and non-empty")
        result[key] = item
    return result


def _print(payload: Any) -> None:
    print(json.dumps(payload, ensure_ascii=False, separators=(",", ":")))


def parser() -> argparse.ArgumentParser:
    root = argparse.ArgumentParser(prog="yesko-control")
    commands = root.add_subparsers(dest="command", required=True)
    snap = commands.add_parser("snapshot")
    snap.add_argument("--json", action="store_true", required=True)
    snap.add_argument("--request-id", type=int)
    stat = commands.add_parser("status")
    stat.add_argument("module", choices=("hotkeys", "touchpad", "media", "downloads", "battery", "network", "updates", "tools", "health"))
    stat.add_argument("--json", action="store_true", required=True)
    stat.add_argument("--request-id", type=int)
    act = commands.add_parser("action")
    act.add_argument("module")
    act.add_argument("action")
    act.add_argument("--param", action="append", default=[])
    act.add_argument("--auth-stdin", action="store_true")
    act.add_argument("--json", action="store_true", required=True)
    task = commands.add_parser("task")
    task.add_argument("module")
    task.add_argument("action")
    task.add_argument("--param", action="append", default=[])
    task.add_argument("--json-lines", action="store_true", required=True)
    update = commands.add_parser("update")
    update.add_argument("operation", choices=("check", "backup", "run", "reapply", "rollback"))
    update.add_argument("--snapshot")
    update.add_argument("--auth-stdin", action="store_true")
    update.add_argument("--json", action="store_true")
    update.add_argument("--json-lines", action="store_true")
    backups = commands.add_parser("backup")
    backup_list_parser = backups.add_subparsers(dest="backup_command", required=True).add_parser("list")
    backup_list_parser.add_argument("--page", type=int, default=1)
    backup_list_parser.add_argument("--page-size", type=int, default=25)
    backup_list_parser.add_argument("--json", action="store_true", required=True)
    return root


def main(argv: list[str] | None = None) -> int:
    args = parser().parse_args(argv)
    try:
        if args.command == "snapshot":
            payload = snapshot()
            if args.request_id is not None:
                payload["requestId"] = args.request_id
        elif args.command == "status":
            payload = status(args.module)
            if args.request_id is not None:
                payload["requestId"] = args.request_id
        elif args.command == "backup":
            payload = backup_list(page=args.page, page_size=args.page_size)
        elif args.command == "action":
            payload = action(args.module, args.action, _params(args.param), auth_stdin=args.auth_stdin)
        elif args.command == "task":
            final_ok = True
            for event in stream_task(args.module, args.action, _params(args.param)):
                event = normalize_ui_payload(event)
                _print(event)
                sys.stdout.flush()
                if event.get("event") == "finished":
                    final_ok = bool(event.get("ok"))
            return 0 if final_ok else 1
        elif args.operation == "check":
            payload = preflight()
        elif args.operation == "reapply":
            payload = reapply()
        elif args.operation == "backup":
            payload = {"ok": True, "action": "backup", "state": "success", "snapshot": str(create_snapshot())}
        elif args.operation == "rollback":
            payload = rollback(args.snapshot)
        else:
            if not args.json_lines:
                raise ControlError("update run requires --json-lines")
            final_ok = True
            for event in run_update(auth_stdin=args.auth_stdin):
                event = normalize_ui_payload(event)
                _print(event)
                sys.stdout.flush()
                if event.get("event") == "finished":
                    final_ok = bool(event.get("ok"))
            return 0 if final_ok else 1
        payload = normalize_ui_payload(payload, request_id=getattr(args, "request_id", None))
        _print(payload)
        return 0 if payload.get("ok", True) else 1
    except (ControlError, ValueError, json.JSONDecodeError) as error:
        _print(normalize_ui_payload({"ok": False, "module": getattr(args, "module", "system"), "action": getattr(args, "action", getattr(args, "operation", "action")), "state": "error", "error": str(error)}))
        return 2


if __name__ == "__main__":
    raise SystemExit(main())
