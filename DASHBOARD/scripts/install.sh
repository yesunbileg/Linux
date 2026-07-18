#!/usr/bin/env bash
set -euo pipefail

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
ROOT="$(cd "$(dirname "$SCRIPT_PATH")/.." && pwd)"
WORKSPACE_ROOT="$(cd "$ROOT/.." && pwd)"

safe_link() {
  local target="$1"
  local link="$2"

  if [[ -e "$link" && ! -L "$link" ]]; then
    printf 'Refusing to replace regular file: %s\n' "$link" >&2
    exit 73
  fi

  mkdir -p "$(dirname "$link")"
  rm -f -- "$link"
  ln -s "$target" "$link"
}

safe_link "$ROOT/bin/yesko" \
  "$HOME/.local/bin/yesko"

safe_link "$WORKSPACE_ROOT/TERMINAL-HOTKEYS/bin/thk" \
  "$HOME/.local/bin/thk"

safe_link "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/tpg" \
  "$HOME/.local/bin/tpg"

safe_link "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/touchpad-action" \
  "$HOME/.local/bin/touchpad-action"

"$WORKSPACE_ROOT/TOUCHPAD-GESTURES/scripts/build-four-finger-tap"

safe_link "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/four-finger-tap" \
  "$HOME/.local/bin/touchpad-four-finger-tap"

FOUR_FINGER_UNIT_SOURCE="$WORKSPACE_ROOT/TOUCHPAD-GESTURES/systemd/touchpad-four-finger-tap.service"
FOUR_FINGER_UNIT_TARGET="$HOME/.config/systemd/user/touchpad-four-finger-tap.service"
if [[ -e "$FOUR_FINGER_UNIT_TARGET" && ! -L "$FOUR_FINGER_UNIT_TARGET" ]] && \
  ! cmp -s "$FOUR_FINGER_UNIT_SOURCE" "$FOUR_FINGER_UNIT_TARGET"; then
  printf 'Refusing to replace custom systemd unit: %s\n' "$FOUR_FINGER_UNIT_TARGET" >&2
  exit 76
fi
mkdir -p "$(dirname "$FOUR_FINGER_UNIT_TARGET")"
rm -f -- "$FOUR_FINGER_UNIT_TARGET"
cp "$FOUR_FINGER_UNIT_SOURCE" "$FOUR_FINGER_UNIT_TARGET"

TOUCHPAD_CONFIG="$WORKSPACE_ROOT/TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.conf"
TOUCHPAD_TEMPLATE="$WORKSPACE_ROOT/TOUCHPAD-GESTURES/config/runtime-templates/touchpad-enabled.conf"
LEGACY_TOUCHPAD_CONFIG="$HOME/.config/hypr/hyprland/yesko-touchpad-gestures.conf"
GESTURES_CONFIG="$HOME/.config/hypr/hyprland/gestures.conf"
SOURCE_LINE="source = $TOUCHPAD_CONFIG"
LEGACY_SOURCE_LINE="source = ~/.config/hypr/hyprland/yesko-touchpad-gestures.conf"
PREVIOUS_SOURCE_LINE="source = $WORKSPACE_ROOT/TERMINAL-HOTKEYS/config/runtime/touchpad-gestures.conf"
LEGACY_DASHBOARD_SOURCE_LINE="source = /mnt/work/PROJECTS/YESKO-Dashboard/Text-Hotkeys/config/runtime/yesko-touchpad-gestures.conf"

mkdir -p "$(dirname "$TOUCHPAD_CONFIG")"
if [[ ! -e "$TOUCHPAD_CONFIG" && ! -L "$TOUCHPAD_CONFIG" ]]; then
  if [[ -f "$LEGACY_TOUCHPAD_CONFIG" ]]; then
    cp "$LEGACY_TOUCHPAD_CONFIG" "$TOUCHPAD_CONFIG"
  else
    cp "$TOUCHPAD_TEMPLATE" "$TOUCHPAD_CONFIG"
  fi
fi

if [[ ! -f "$GESTURES_CONFIG" ]]; then
  printf 'Missing Hyprland gestures config: %s\n' "$GESTURES_CONFIG" >&2
  exit 74
fi

for stale_source in \
  "$LEGACY_SOURCE_LINE" \
  "$PREVIOUS_SOURCE_LINE" \
  "$LEGACY_DASHBOARD_SOURCE_LINE"; do
  if ! grep -Fxq "$stale_source" "$GESTURES_CONFIG"; then
    continue
  fi
  temporary_config="$(mktemp "$(dirname "$GESTURES_CONFIG")/.terminal-dashboard-gestures.XXXXXX")"
  awk -v source="$stale_source" '$0 != source' "$GESTURES_CONFIG" > "$temporary_config"
  chmod --reference="$GESTURES_CONFIG" "$temporary_config"
  mv "$temporary_config" "$GESTURES_CONFIG"
done

if ! grep -Fxq "$SOURCE_LINE" "$GESTURES_CONFIG"; then
  printf '\n%s\n' "$SOURCE_LINE" >> "$GESTURES_CONFIG"
fi

rm -f -- "$LEGACY_TOUCHPAD_CONFIG"

safe_link "$WORKSPACE_ROOT/YOUTUBE-DOWNLOADER/bin/ytd" \
  "$HOME/.local/bin/ytd"

safe_link "$WORKSPACE_ROOT/BATTERY-CONTROL/bin/bat" \
  "$HOME/.local/bin/bat"

safe_link "$WORKSPACE_ROOT/CANVAS-TREE-UPDATER/ctu" \
  "$HOME/.local/bin/ctu"

safe_link "$WORKSPACE_ROOT/SYSTEM-DOCTOR/bin/doc" \
  "$HOME/.local/bin/doc"

safe_link "$WORKSPACE_ROOT/SYNCTHING-MANAGER/bin/syn" \
  "$HOME/.local/bin/syn"

for legacy_link in \
  "$HOME/.local/bin/hk" \
  "$HOME/.local/bin/yt" \
  "$HOME/.local/bin/100" \
  "$HOME/.local/bin/yesko-canvas-tree-update" \
  "$HOME/.local/bin/yesko-touchpad-action" \
  "$HOME/.local/lib/yesko/dashboard.py" \
  "$HOME/.local/lib/yesko/hotkey.py"; do
  if [[ -L "$legacy_link" ]]; then
    rm -f -- "$legacy_link"
  fi
done
rmdir "$HOME/.local/lib/yesko" 2>/dev/null || true

hyprctl reload
if hyprctl configerrors | grep -q .; then
  printf 'Hyprland rejected the gesture configuration.\n' >&2
  exit 75
fi

systemctl --user daemon-reload
if cmp -s "$TOUCHPAD_CONFIG" "$TOUCHPAD_TEMPLATE"; then
  systemctl --user enable --now touchpad-four-finger-tap.service
else
  systemctl --user disable --now touchpad-four-finger-tap.service >/dev/null 2>&1 || true
fi

printf 'PASS: TERMINAL-DASHBOARD runtime links installed\n'
