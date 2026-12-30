#!/usr/bin/env bash
# Exercise the real runner without touching the desktop clipboard or active app.
set -euo pipefail

ROOT="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)"
RUNNER="$ROOT/../../features/hotkey-to-text/bin/text-hotkey"
FILTER="$ROOT/../../features/hotkey-to-text/bin/cliphist-store-filter"
temporary_root="$(mktemp -d)"
trap 'rm -rf -- "$temporary_root"' EXIT

mkdir -p "$temporary_root/bin" "$temporary_root/runtime"
export XDG_RUNTIME_DIR="$temporary_root/runtime"
export HYPRLAND_INSTANCE_SIGNATURE="test-instance"
export WAYLAND_DISPLAY="wayland-test"
export YESKO_HYPRLAND_SOCKET="$temporary_root/runtime/hyprland.sock"
export YESKO_HYPR_IPC_HELPER="$temporary_root/bin/yesko-hypr-ipc"
export TEST_LOG="$temporary_root/log"
export TEST_COPY_DIR="$temporary_root/copies"
export TEST_COPY_COUNT="$temporary_root/copy-count"
export XDG_STATE_HOME="$temporary_root/state"
export PATH="$temporary_root/bin:$PATH"
mkdir -p "$TEST_COPY_DIR"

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
socket_server_pid=$!
trap 'kill "$socket_server_pid" 2>/dev/null || true; rm -rf -- "$temporary_root"' EXIT
for _ in {1..50}; do
  [[ -S "$YESKO_HYPRLAND_SOCKET" ]] && break
  sleep 0.01
done
[[ -S "$YESKO_HYPRLAND_SOCKET" ]]

cat > "$temporary_root/bin/cliphist" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  list)
    printf '101\tYESKO\n'
    printf '102\t[[ binary data 11 B png 1x1 ]]\n'
    printf '103\tline one\\nline two\\n\n'
    ;;
  decode)
    IFS= read -r entry
    case "${entry%%$'\t'*}" in
      101) printf 'YESKO' ;;
      102) printf '%s' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j3uoAAAAASUVORK5CYII=' | base64 -d ;;
      103) printf 'line one\nline two\n' ;;
      *) exit 67 ;;
    esac
    ;;
  *)
    exit 64
    ;;
esac
EOF

cat > "$temporary_root/bin/wl-paste" <<'EOF'
#!/usr/bin/env bash
list_types=0
mime_type=""
while (( $# )); do
  case "$1" in
    --list-types) list_types=1; shift ;;
    --no-newline) shift ;;
    --type) mime_type="${2:-}"; shift 2 ;;
    *) exit 64 ;;
  esac
done
count="$(<"$TEST_COPY_COUNT")"
if (( count > 0 )) && [[ -f "$TEST_COPY_DIR/$count.type" ]]; then
  offered="$(<"$TEST_COPY_DIR/$count.type")"
  if [[ "$offered" == clear ]]; then
    printf 'Nothing is copied\n' >&2
    exit 1
  fi
  if (( list_types )); then
    printf '%s\n' "$offered"
  elif [[ "$mime_type" == "$offered" ]]; then
    cat "$TEST_COPY_DIR/$count.data"
  else
    exit 1
  fi
  exit 0
fi
if [[ "${TEST_EMPTY_CLIPBOARD:-0}" == 1 ]]; then
  printf 'Nothing is copied\n' >&2
  exit 1
fi
if (( list_types )); then
  printf 'text/plain;charset=utf-8\ntext/plain\n'
  exit 0
fi
if [[ -n "$mime_type" ]]; then
  printf 'ORIGINAL'
  exit 0
fi
exit 64
EOF

cat > "$temporary_root/bin/wl-copy" <<'EOF'
#!/usr/bin/env bash
foreground=0
clear=0
mime_type="infer"
while (( $# )); do
  case "$1" in
    --foreground) foreground=1; shift ;;
    --clear) clear=1; shift ;;
    --type) mime_type="$2"; shift 2 ;;
    *) shift ;;
  esac
done
count="$(<"$TEST_COPY_COUNT")"
count=$((count + 1))
printf '%s' "$count" > "$TEST_COPY_COUNT"
if (( clear )); then
  printf 'clear\n' > "$TEST_COPY_DIR/$count.type"
  : > "$TEST_COPY_DIR/$count.data"
  exit 0
fi
printf '%s\n' "$mime_type" > "$TEST_COPY_DIR/$count.type"
cat > "$TEST_COPY_DIR/$count.data"
events="$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/history-events"
if [[ -e "$events" ]]; then
  printf 'ignored\n' >> "$events"
fi
if (( foreground )); then
  transfer_log="$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/clipboard-transfer.log"
  printf 'ext_data_control_source_v1#13.send("text/plain", fd 4)\n' >> "$transfer_log"
  while :; do sleep 0.05; done
fi
EOF

cat > "$temporary_root/bin/hyprctl" <<'EOF'
#!/usr/bin/env bash
printf 'FORBIDDEN hyprctl fallback: %s\n' "$*" >> "$TEST_LOG"
exit 99
EOF

cat > "$temporary_root/bin/yesko-hypr-ipc" <<'EOF'
#!/usr/bin/env bash
case "${1:-}" in
  probe)
    printf 'PASS: native Hyprland IPC ready · active class: kitty\n'
    ;;
  action)
    [[ "${2:-}" == "paste" || "${2:-}" == "paste-image" ]] || exit 64
    printf '%s\n' "$2" > "$TEST_LOG.action"
    printf 'native-attempt\n' >> "$TEST_LOG"
    if [[ "${YESKO_FORCE_NATIVE_PASTE_FAIL:-}" == "1" ]]; then
      printf 'native paste failure\n' >&2
      exit 69
    fi
    if [[ "${YESKO_SUPPRESS_TRANSFER_ACK:-}" != "1" ]]; then
      printf 'ext_data_control_source_v1#13.send("text/plain", fd 4)\n' \
        >> "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/clipboard-transfer.log"
    fi
    printf 'native-dispatch\n' >> "$TEST_LOG"
    ;;
  *)
    exit 64
    ;;
esac
EOF

chmod +x "$temporary_root/bin"/*
printf '0' > "$TEST_COPY_COUNT"

reset_test() {
  rm -f "$TEST_COPY_DIR"/*
  printf '0' > "$TEST_COPY_COUNT"
  : > "$TEST_LOG"
}

expect_bytes() {
  local path="$1"
  shift
  "$@" > "$temporary_root/expected"
  cmp "$path" "$temporary_root/expected"
}

"$RUNNER" --probe-session | grep -Fx 'PASS: native Hyprland IPC ready · active class: kitty'

reset_test
TEST_EMPTY_CLIPBOARD=1 "$RUNNER" alt-q
if [[ "$(cat "$TEST_LOG")" != $'native-attempt\nnative-dispatch' ]]; then
  printf 'Alt+Q from an empty clipboard did not dispatch exactly once.\n' >&2
  cat "$TEST_LOG" >&2
  exit 1
fi
cmp "$TEST_COPY_DIR/1.data" "$ROOT/../../features/hotkey-to-text/config/runtime/snippets/alt-q.txt"
[[ "$(<"$TEST_COPY_DIR/1.type")" == "text/plain;charset=utf-8" ]]
[[ "$(<"$TEST_COPY_DIR/2.type")" == "clear" ]]
[[ ! -s "$TEST_COPY_DIR/2.data" ]]
[[ ! -e "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction" ]]

mkdir -p "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction"
printf '%s\n' "$$" > "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/pid"
: > "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/history-events"
printf '\211PNG\r\n\032\nIMG' > "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/offered"
printf '\211PNG\r\n\032\nIMG' | "$FILTER"
grep -Fx 'ignored' "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/history-events"
rm -f "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/pid" \
  "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/history-events" "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/offered"
rmdir "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction"

reset_test
"$RUNNER" history-1
if [[ "$(cat "$TEST_LOG")" != $'native-attempt\nnative-dispatch' ]]; then
  printf 'Alt+1 dispatched more or less than once.\n' >&2
  cat "$TEST_LOG" >&2
  exit 1
fi
expect_bytes "$TEST_COPY_DIR/1.data" printf 'YESKO'
expect_bytes "$TEST_COPY_DIR/2.data" printf 'ORIGINAL'
[[ "$(<"$TEST_COPY_DIR/1.type")" == "text/plain;charset=utf-8" ]]
[[ "$(<"$TEST_COPY_DIR/2.type")" == "text/plain;charset=utf-8" ]]
[[ ! -e "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction" ]]

reset_test
if YESKO_FORCE_NATIVE_PASTE_FAIL=1 "$RUNNER" history-1 >/dev/null 2>&1; then
  printf 'A failed native dispatch was reported as successful.\n' >&2
  exit 1
fi
if [[ "$(cat "$TEST_LOG")" != 'native-attempt' ]]; then
  printf 'A failed native dispatch invoked a fallback.\n' >&2
  cat "$TEST_LOG" >&2
  exit 1
fi

reset_test
if YESKO_SUPPRESS_TRANSFER_ACK=1 "$RUNNER" history-1 >/dev/null 2>&1; then
  printf 'A paste without a clipboard transfer acknowledgement was reported as successful.\n' >&2
  exit 1
fi
[[ ! -e "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction" ]]

reset_test
"$RUNNER" history-2
if [[ "$(cat "$TEST_LOG")" != $'native-attempt\nnative-dispatch' ]]; then
  printf 'Alt+2 image dispatched more or less than once.\n' >&2
  cat "$TEST_LOG" >&2
  exit 1
fi
printf '%s' 'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+j3uoAAAAASUVORK5CYII=' | base64 -d > "$temporary_root/expected.png"
cmp "$TEST_COPY_DIR/1.data" "$temporary_root/expected.png"
[[ "$(<"$TEST_LOG.action")" == "paste-image" ]]
expect_bytes "$TEST_COPY_DIR/2.data" printf 'ORIGINAL'

reset_test
mkdir -p "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction"
: > "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction/history-events"
"$RUNNER" history-3
expect_bytes "$TEST_COPY_DIR/1.data" printf 'line one\nline two\n'
expect_bytes "$TEST_COPY_DIR/2.data" printf 'ORIGINAL'
if [[ -e "$XDG_RUNTIME_DIR/text-hotkey-clipboard-transaction" ]]; then
  printf 'Legacy transaction state was not cleaned.\n' >&2
  exit 1
fi

printf 'PASS: empty-clipboard Alt+Q and Alt+1-3 use one exact native dispatch\n'
