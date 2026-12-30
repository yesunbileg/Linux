#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo_root="$(cd "$root/.." && pwd)"

"$root/bin/phone" --help | grep -Fq 'interactive Custom'
for mode in {1..6}; do
  [[ ! -e "$root/bin/phone${mode}" && ! -L "$root/bin/phone${mode}" ]]
done
payload="$($root/bin/phone-control status --json)"
python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["module"] == "phone" and set(p["tools"]) == {"adb","scrcpy","pactl"}' <<<"$payload"
for retired_helper in "$root/bin/on" "$root/bin/off" "$root/libexec/sudo-password-mode"; do
  [[ ! -e "$retired_helper" && ! -L "$retired_helper" ]]
done
grep -Fq 'remove_retired_launcher "$HOME/.local/bin/on"' \
  "$repo_root/01-YESKO-CORE/01-CLI-DESIGN/scripts/install.sh"
grep -Fq 'remove_retired_launcher "$HOME/.local/bin/off"' \
  "$repo_root/01-YESKO-CORE/01-CLI-DESIGN/scripts/install.sh"
grep -Fq 'lib/yesko-auto-copy-shell.py' "$root/bin/yesko-auto-copy-shell"
if grep -Fq '.local/lib/yesko-auto-copy-shell' "$root/bin/yesko-auto-copy-shell"; then
  printf 'auto-copy launcher still uses an external source path\n' >&2
  exit 1
fi
PYTHONDONTWRITEBYTECODE=1 python3 -c 'import ast,pathlib,sys; ast.parse(pathlib.Path(sys.argv[1]).read_text())' \
  "$root/lib/yesko-auto-copy-shell.py"

phone_tmp="$(mktemp -d)"
trap 'find "$phone_tmp" -depth -delete' EXIT
mkdir -p "$phone_tmp/bin"
cat >"$phone_tmp/bin/adb" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$*" >>"$PHONE_TEST_LOG"
case "${1:-}" in
  pair)
    IFS= read -r code
    [[ "$code" == 123456 && "${2:-}" == 192.168.1.9:37123 ]]
    printf 'Successfully paired\n'
    ;;
  connect)
    [[ "${2:-}" == 192.168.1.9:40111 || "${2:-}" == 192.168.1.10:43344 ]]
    printf 'connected\n'
    ;;
  -s)
    case "${2:-}" in
      192.168.1.9:40111) model='Test phone'; serial='test-hardware' ;;
      192.168.1.10:43344) model='Second phone'; serial='other-hardware' ;;
      *) exit 9 ;;
    esac
    case "$3:${5:-}" in
      get-state:) printf 'device\n' ;;
      shell:ro.product.model) printf '%s\n' "$model" ;;
      shell:ro.serialno) printf '%s\n' "$serial" ;;
      *) exit 9 ;;
    esac
    ;;
  *) exit 9 ;;
esac
EOF
chmod +x "$phone_tmp/bin/adb"
export PHONE_TEST_LOG="$phone_tmp/adb.log" PATH="$phone_tmp/bin:$PATH" \
  XDG_CACHE_HOME="$phone_tmp/cache" XDG_STATE_HOME="$phone_tmp/state"
printf '%s\n' 123456 | "$root/bin/phone-control" pair \
  --pair-endpoint 192.168.1.9:37123 --connect-endpoint 192.168.1.9:40111 \
  | python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["ok"] and p["device"]["model"] == "Test phone"'
if grep -Fq '123456' "$phone_tmp/adb.log" || grep -FRq '123456' "$XDG_STATE_HOME"; then
  printf 'Unexpected pairing code in saved state or command arguments\n' >&2
  exit 1
fi
"$root/bin/phone-control" status --json \
  | python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["saved_wifi"]["endpoint"] == "192.168.1.9:40111"'
"$root/bin/phone-control" run --connection Wi-Fi --endpoint 192.168.1.10:43344 --display false \
  | python3 -c 'import json,sys; p=json.load(sys.stdin); assert [d["model"] for d in p["saved_devices"]] == ["Second phone","Test phone"]'
"$root/bin/phone-control" run --connection Wi-Fi --endpoint 192.168.1.9:40111 --identity test-hardware --display false \
  | python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["ok"] and p["target"] == "192.168.1.9:40111"'
"$root/bin/phone-control" status --json \
  | python3 -c 'import json,sys; p=json.load(sys.stdin); assert [d["endpoint"] for d in p["saved_devices"]] == ["192.168.1.9:40111","192.168.1.10:43344"]'
printf 'PASS: terminal hotkeys and phone launcher checks\n'
