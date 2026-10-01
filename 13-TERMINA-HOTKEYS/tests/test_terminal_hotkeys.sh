#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
repo_root="$(cd "$root/.." && pwd)"

for mode in 1 2 3 4 5; do
  "$root/bin/phone${mode}" --help >/dev/null
done
payload="$($root/bin/phone-control status --json)"
python3 -c 'import json,sys; p=json.load(sys.stdin); assert p["module"] == "phone" and set(p["tools"]) == {"adb","scrcpy","wpctl"}' <<<"$payload"
for retired_helper in "$root/bin/on" "$root/bin/off" "$root/libexec/sudo-password-mode"; do
  [[ ! -e "$retired_helper" && ! -L "$retired_helper" ]]
done
grep -Fq 'remove_retired_launcher "$HOME/.local/bin/on"' \
  "$repo_root/01-YCC-CORE/01-CLI-DESIGN/scripts/install.sh"
grep -Fq 'remove_retired_launcher "$HOME/.local/bin/off"' \
  "$repo_root/01-YCC-CORE/01-CLI-DESIGN/scripts/install.sh"
grep -Fq 'lib/yesko-auto-copy-shell.py' "$root/bin/yesko-auto-copy-shell"
if grep -Fq '.local/lib/yesko-auto-copy-shell' "$root/bin/yesko-auto-copy-shell"; then
  printf 'auto-copy launcher still uses an external source path\n' >&2
  exit 1
fi
PYTHONDONTWRITEBYTECODE=1 python3 -c 'import ast,pathlib,sys; ast.parse(pathlib.Path(sys.argv[1]).read_text())' \
  "$root/lib/yesko-auto-copy-shell.py"

phone5_tmp="$(mktemp -d)"
trap 'find "$phone5_tmp" -depth -delete' EXIT
mkdir -p "$phone5_tmp/bin"
cat >"$phone5_tmp/bin/adb" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$PHONE5_TEST_LOG"
case "${1:-}" in
  start-server) exit 0 ;;
  mdns)
    printf 'adb-pair _adb-tls-pairing._tcp 192.168.1.9:37123\n'
    printf 'adb-connect _adb-tls-connect._tcp 192.168.1.9:40111\n'
    ;;
  pair)
    IFS= read -r code
    [[ "$code" == 123456 && "${2:-}" == 192.168.1.9:37123 ]]
    printf 'Successfully paired\n'
    ;;
  connect) [[ "${2:-}" == 192.168.1.9:40111 ]]; printf 'connected\n' ;;
  -s) [[ "${2:-}" == 192.168.1.9:40111 && "${3:-}" == get-state ]]; printf 'device\n' ;;
  *) exit 9 ;;
esac
EOF
chmod +x "$phone5_tmp/bin/adb"
PHONE5_TEST_LOG="$phone5_tmp/adb.log" PATH="$phone5_tmp/bin:$PATH" \
  XDG_CACHE_HOME="$phone5_tmp/cache" \
  bash -c 'printf "%s\n" 123456 | "$1/bin/phone5"' _ "$root" \
  | grep -Fq 'paired and connected: 192.168.1.9:40111'
! grep -Fq '123456' "$phone5_tmp/adb.log"
[[ "$(<"$phone5_tmp/cache/phone-use/last-wireless-endpoint")" == 192.168.1.9:40111 ]]
printf 'PASS: terminal hotkeys and phone launcher checks\n'
