#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)"
RUNTIME_PROJECT="$ROOT/../04-YESKO-RUNTIME"
temporary_root="$(mktemp -d)"
socket_pid=""
cleanup() {
  if [[ -n "$socket_pid" ]]; then
    kill "$socket_pid" 2>/dev/null || true
  fi
  rm -rf -- "$temporary_root"
}
trap cleanup EXIT

export XDG_RUNTIME_DIR="$temporary_root/runtime"
export HYPRLAND_INSTANCE_SIGNATURE="test-session"
export WAYLAND_DISPLAY="wayland-test"
export YESKO_HYPRLAND_CONFIG_PROVIDER="lua"
export YESKO_HYPRLAND_SOCKET="$XDG_RUNTIME_DIR/hyprland.sock"
export YESKO_HYPRLAND_ENV_FILE="$XDG_RUNTIME_DIR/yesko/hyprland-session.env"
export YESKO_SKIP_SYSTEMD_IMPORT=1
mkdir -p "$XDG_RUNTIME_DIR"

python3 - "$YESKO_HYPRLAND_SOCKET" <<'PY' &
import socket
import sys

server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
server.bind(sys.argv[1])
server.listen()
while True:
    connection, _ = server.accept()
    connection.close()
PY
socket_pid=$!
for _ in {1..50}; do
  [[ -S "$YESKO_HYPRLAND_SOCKET" ]] && break
  sleep 0.01
done
[[ -S "$YESKO_HYPRLAND_SOCKET" ]]

"$RUNTIME_PROJECT/bin/capture-hyprland-session"
[[ "$(stat -c '%a' "$(dirname "$YESKO_HYPRLAND_ENV_FILE")")" == "700" ]]
[[ "$(stat -c '%a' "$YESKO_HYPRLAND_ENV_FILE")" == "600" ]]
expected=$'HYPRLAND_INSTANCE_SIGNATURE=test-session\nWAYLAND_DISPLAY=wayland-test\nYESKO_HYPRLAND_CONFIG_PROVIDER=lua'
[[ "$(cat "$YESKO_HYPRLAND_ENV_FILE")" == "$expected" ]]

unset HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY YESKO_HYPRLAND_CONFIG_PROVIDER
# shellcheck source=../../04-YESKO-RUNTIME/lib/hyprland-session.sh
source "$RUNTIME_PROJECT/lib/hyprland-session.sh"
yesko_load_hyprland_environment "session-cache-test"
[[ "$HYPRLAND_INSTANCE_SIGNATURE" == "test-session" ]]
[[ "$WAYLAND_DISPLAY" == "wayland-test" ]]
[[ "$YESKO_HYPRLAND_CONFIG_PROVIDER" == "lua" ]]

# A first one-shot Lua hotkey must be able to create the complete cache itself
# when the session-start optimization has not run yet.
rm -f "$YESKO_HYPRLAND_ENV_FILE"
unset HYPRLAND_INSTANCE_SIGNATURE WAYLAND_DISPLAY
mkdir -p "$temporary_root/bin"
cat > "$temporary_root/bin/pgrep" <<'EOF'
#!/usr/bin/env bash
printf '4242\n'
EOF
cat > "$temporary_root/bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
printf '[{"pid":4242,"instance":"cold-session","wl_socket":"wayland-cold"}]\n'
EOF
chmod +x "$temporary_root/bin/pgrep" "$temporary_root/bin/hyprctl"
PATH="$temporary_root/bin:$PATH"
export PATH
yesko_load_hyprland_environment "cold-session-cache-test"
[[ "$HYPRLAND_INSTANCE_SIGNATURE" == "cold-session" ]]
[[ "$WAYLAND_DISPLAY" == "wayland-cold" ]]
cold_expected=$'HYPRLAND_INSTANCE_SIGNATURE=cold-session\nWAYLAND_DISPLAY=wayland-cold\nYESKO_HYPRLAND_CONFIG_PROVIDER=lua'
[[ "$(cat "$YESKO_HYPRLAND_ENV_FILE")" == "$cold_expected" ]]

printf 'PASS: atomic Hyprland session cache, fast path, and cold one-shot discovery\n'
