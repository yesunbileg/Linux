#!/usr/bin/env bash
# Real clipboard transaction on a headless wlroots compositor with a fake
# Hyprland socket that "pastes" by reading the clipboard. Needs sway,
# wl-clipboard, python3.
set -euo pipefail
cd "$(dirname "$0")/../.."
bin="$PWD/target/release/yesko"
work="$PWD/target/clip-e2e"
rm -rf "$work"; mkdir -p "$work"/{run,home/.local/share/yesko/snippets}
chmod 700 "$work/run"
export HOME="$work/home" XDG_RUNTIME_DIR="$work/run"
unset XDG_DATA_HOME XDG_CONFIG_HOME WAYLAND_DISPLAY
: > "$work/sway.conf"
WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=pixman sway -c "$work/sway.conf" >"$work/sway.log" 2>&1 &
sway=$!
export HYPRLAND_INSTANCE_SIGNATURE=fake
mkdir -p "$XDG_RUNTIME_DIR/hypr/fake"
for _ in $(seq 50); do
    sock=$(find "$work/run" -maxdepth 1 -name 'wayland-*' ! -name '*.lock' | head -1)
    [[ -n $sock ]] && break
    sleep 0.1
done
export WAYLAND_DISPLAY="${sock##*/}"
python3 - "$XDG_RUNTIME_DIR/hypr/fake/.socket.sock" "$work/pasted" <<'PY' &
import socket, subprocess, sys
server = socket.socket(socket.AF_UNIX); server.bind(sys.argv[1]); server.listen()
while True:
    conn, _ = server.accept()
    request = conn.recv(4096).decode()
    if request == "j/activewindow":
        conn.sendall(b'{"address":"0xabc","class":"kitty"}')
    elif request.startswith("dispatch "):
        data = subprocess.run(["wl-paste", "-n"], capture_output=True, timeout=3).stdout
        open(sys.argv[2], "ab").write(data + b"|" + (b"SHIFT" if "CTRL SHIFT" in request else b"CTRL") + b"\n")
        conn.sendall(b"ok")
    elif request:
        conn.sendall(b"ok")
    conn.close()
PY
fake=$!
trap 'kill $fake $sway 2>/dev/null || true; wl-copy --clear 2>/dev/null || true' EXIT
sleep 0.5
printf 'сайн уу' > "$HOME/.local/share/yesko/snippets/alt-a.txt"

printf '<b>keep me</b>' | wl-copy --type text/html
sleep 0.2
timeout 10 "$bin" hotkey run alt-a
sleep 0.3
[[ "$(cat "$work/pasted")" == 'сайн уу|SHIFT' ]] || { echo "FAIL paste: $(cat "$work/pasted")"; exit 1; }
[[ "$(wl-paste -n -t text/html)" == '<b>keep me</b>' ]] || { echo "FAIL restore: $(wl-paste -l)"; exit 1; }
echo "PASS: pasted snippet and restored text/html selection"

# Second run must not block on a lock held by the restored clipboard owner.
timeout 10 "$bin" hotkey run alt-a || { echo "FAIL second paste (lock held?)"; exit 1; }
[[ $(wc -l < "$work/pasted") -eq 2 ]]
echo "PASS: consecutive pastes"

wl-copy --clear; sleep 0.2
timeout 10 "$bin" hotkey run alt-a
sleep 0.3
[[ -z "$(wl-paste -l 2>/dev/null)" ]] || { echo "FAIL empty clipboard not restored: $(wl-paste -l)"; exit 1; }
echo "PASS: empty clipboard stays empty"
