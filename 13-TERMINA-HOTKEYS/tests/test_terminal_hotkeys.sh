#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

for mode in 1 2 3 4; do
  "$root/bin/phone${mode}" --help >/dev/null
done
payload="$($root/bin/phone-control status --json)"
python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["module"] == "phone" and set(p["tools"]) == {"adb","scrcpy","wpctl"}' <<<"$payload"
grep -Fq 'pkexec "$root/libexec/sudo-password-mode" on' "$root/bin/on"
grep -Fq 'pkexec "$root/libexec/sudo-password-mode" off' "$root/bin/off"
if grep -Eq 'sudo (rm|tee|chmod|visudo|-v)' "$root/bin/on" "$root/bin/off"; then
  printf 'terminal sudo authorization must not be used\n' >&2
  exit 1
fi
grep -Fq 'visudo -cf "$temporary"' "$root/libexec/sudo-password-mode"
grep -Fq 'lib/yesko-auto-copy-shell.py' "$root/bin/yesko-auto-copy-shell"
if grep -Fq '.local/lib/yesko-auto-copy-shell' "$root/bin/yesko-auto-copy-shell"; then
  printf 'auto-copy launcher still uses an external source path\n' >&2
  exit 1
fi
PYTHONDONTWRITEBYTECODE=1 python3 -c 'import ast,pathlib,sys; ast.parse(pathlib.Path(sys.argv[1]).read_text())' \
  "$root/lib/yesko-auto-copy-shell.py"
printf 'PASS: terminal hotkeys and phone launcher checks\n'
