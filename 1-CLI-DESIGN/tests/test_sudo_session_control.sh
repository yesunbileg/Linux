#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)"
TOOL="$ROOT/../17-SUDO-SESSION-CONTROL/bin/sudo-session"
temporary_root="$(mktemp -d)"
trap 'rm -rf -- "$temporary_root"' EXIT

mkdir -p "$temporary_root/bin" "$temporary_root/etc"

cat > "$temporary_root/bin/sudo" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
case "${1:-}" in
  -v|-k)
    exit 0
    ;;
  -n)
    shift
    exec "$@"
    ;;
  *)
    exec "$@"
    ;;
esac
EOF
chmod +x "$temporary_root/bin/sudo"

cat > "$temporary_root/bin/visudo" <<'EOF'
#!/usr/bin/env bash
set -euo pipefail
[[ "${1:-}" == "-cf" ]]
[[ -f "${2:-}" ]]
EOF
chmod +x "$temporary_root/bin/visudo"

environment=(
  "PATH=$temporary_root/bin:$PATH"
  "SUDO_SESSION_SUDO_BIN=$temporary_root/bin/sudo"
  "SUDO_SESSION_VISUDO_BIN=$temporary_root/bin/visudo"
  "SUDO_SESSION_SUDOERS_FILE=$temporary_root/etc/90-yesko-sudo-session"
  "SUDO_SESSION_USER=yesko-test"
)

env "${environment[@]}" "$TOOL" --self-test | grep -Fx 'PASS: sudo-session command and sudoers validation dependencies ready'
env "${environment[@]}" "$TOOL" set 15 | grep -Fx 'PASS: sudo cache timeout set to 15 minute(s) for yesko-test'
grep -Fx 'Defaults:yesko-test timestamp_timeout=15' "$temporary_root/etc/90-yesko-sudo-session"
[[ "$(stat -c %a "$temporary_root/etc/90-yesko-sudo-session")" == "440" ]]
env "${environment[@]}" "$TOOL" status | grep -Fx '  YESKO timeout: 15 minute(s)'
env "${environment[@]}" "$TOOL" lock | grep -Fx 'PASS: current terminal sudo cache locked'
env "${environment[@]}" "$TOOL" reset | grep -Fx 'PASS: removed YESKO sudo timeout policy and locked the current cache'
[[ ! -e "$temporary_root/etc/90-yesko-sudo-session" ]]

printf '%s\n' 'PASS: sudo-session validates, installs, reports, locks, and resets a user-scoped policy'
