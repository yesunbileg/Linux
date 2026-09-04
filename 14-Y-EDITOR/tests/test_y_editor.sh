#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
temporary="$(mktemp -d)"
trap 'rm -rf -- "$temporary"' EXIT
touch "$temporary/y-editor"
chmod 0755 "$temporary/y-editor"

export Y_EDITOR_CONFIG="$temporary/swappy-enabled"
export Y_EDITOR_BINARY="$temporary/y-editor"
"$root/bin/y-editor-control" set on >/dev/null
[[ "$(<"$Y_EDITOR_CONFIG")" == 1 ]]
"$root/bin/y-editor-control" set off >/dev/null
[[ "$(<"$Y_EDITOR_CONFIG")" == 0 ]]
payload="$("$root/bin/y-editor-control" status --json)"
python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["available"] is True and p["enabled"] is False' <<<"$payload"
grep -Fq 'exec /usr/bin/swappy "$@"' "$root/bin/swappy"
printf 'PASS: Y Editor control checks\n'
