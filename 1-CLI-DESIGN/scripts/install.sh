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

YESKO_RUNTIME="$WORKSPACE_ROOT/7-YESKO-RUNTIME"
"$YESKO_RUNTIME/scripts/build-hyprland-ipc"
safe_link "$YESKO_RUNTIME/bin/yesko-hypr-ipc" \
  "$HOME/.local/bin/yesko-hypr-ipc"
safe_link "$YESKO_RUNTIME/bin/capture-hyprland-session" \
  "$HOME/.local/bin/capture-hyprland-session"

safe_link "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/thk" \
  "$HOME/.local/bin/thk"

safe_link "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/text-hotkey" \
  "$HOME/.local/bin/text-hotkey"

safe_link "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/cliphist-store-filter" \
  "$HOME/.local/bin/cliphist-store-filter"

safe_link "$WORKSPACE_ROOT/3-SCREEN-TO-TEXT/bin/screen-to-text" \
  "$HOME/.local/bin/screen-to-text"

safe_link "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/config/runtime/snippets" \
  "$HOME/.config/text-hotkeys/snippets"

HOTKEY_LUA="$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua"
HYPR_USER_FILE="$HOME/.config/caelestia/hypr-user.lua"
SESSION_LUA="$YESKO_RUNTIME/hypr/session-environment.lua"
SCREENSHOT_LUA="$ROOT/hypr/screenshot-hotkeys.lua"
SCREENSHOT_COMMENT='-- YESKO DASHBOARD: screenshot hotkeys.'
SESSION_SOURCE_LINE="dofile(\"$SESSION_LUA\")"
HOTKEY_SOURCE_LINE="dofile(\"$HOTKEY_LUA\")"
SCREENSHOT_SOURCE_LINE="dofile(\"$SCREENSHOT_LUA\")"
mkdir -p "$(dirname "$HYPR_USER_FILE")"
touch "$HYPR_USER_FILE"
for stale_source in \
  'dofile("/mnt/work/PROJECTS/LINUX/screen-to-text/hypr/screen-to-text.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/5-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/DASHBOARD/hypr/screenshot-hotkeys.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/7-YESKO-RUNTIME/hypr/session-environment.lua")' \
  'dofile("/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/CLI/hypr/screenshot-hotkeys.lua")' \
  "dofile(\"$WORKSPACE_ROOT/CLI/DASHBOARD/hypr/screenshot-hotkeys.lua\")" \
  "dofile(\"$WORKSPACE_ROOT/CLI/TERMINAL-HOTKEYS/hypr/text-hotkeys.lua\")" \
  "dofile(\"$WORKSPACE_ROOT/CLI/YESKO-RUNTIME/hypr/session-environment.lua\")" \
  "dofile(\"$WORKSPACE_ROOT/YESKO-RUNTIME/hypr/session-environment.lua\")" \
  "dofile(\"$WORKSPACE_ROOT/HOTKEY-TO-TEXT/hypr/text-hotkeys.lua\")"; do
  if grep -Fxq "$stale_source" "$HYPR_USER_FILE"; then
    temporary_config="$(mktemp "$(dirname "$HYPR_USER_FILE")/.terminal-dashboard-user.XXXXXX")"
    awk -v source="$stale_source" '$0 != source' "$HYPR_USER_FILE" > "$temporary_config"
    chmod --reference="$HYPR_USER_FILE" "$temporary_config"
    mv "$temporary_config" "$HYPR_USER_FILE"
  fi
done
if ! grep -Fxq "$SESSION_SOURCE_LINE" "$HYPR_USER_FILE"; then
  printf '\n-- YESKO RUNTIME: on-demand Hyprland session cache.\n%s\n' \
    "$SESSION_SOURCE_LINE" >> "$HYPR_USER_FILE"
fi
if ! grep -Fxq "$HOTKEY_SOURCE_LINE" "$HYPR_USER_FILE"; then
  printf '\n-- YESKO HOTKEY-TO-TEXT: project-local generated bindings.\n%s\n' \
    "$HOTKEY_SOURCE_LINE" >> "$HYPR_USER_FILE"
fi
temporary_config="$(mktemp "$(dirname "$HYPR_USER_FILE")/.terminal-dashboard-screenshot.XXXXXX")"
awk -v marker="$SCREENSHOT_COMMENT" -v source="$SCREENSHOT_SOURCE_LINE" \
  '$0 != marker && $0 != source { print }' "$HYPR_USER_FILE" > "$temporary_config"
chmod --reference="$HYPR_USER_FILE" "$temporary_config"
printf '\n%s\n%s\n' "$SCREENSHOT_COMMENT" "$SCREENSHOT_SOURCE_LINE" >> "$temporary_config"
mv "$temporary_config" "$HYPR_USER_FILE"

# The Lua provider above is the canonical hotkey source. Remove only the
# obsolete plain-Hyprland include that routes keys to legacy action IDs.
LEGACY_HOTKEY_PARENT="$HOME/.config/hypr/hyprland/keybinds.conf"
LEGACY_HOTKEY_SOURCE="source = $HOME/.config/hypr/hyprland/text-hotkeys.conf"
if [[ -f "$LEGACY_HOTKEY_PARENT" ]] && grep -Fxq "$LEGACY_HOTKEY_SOURCE" "$LEGACY_HOTKEY_PARENT"; then
  temporary_config="$(mktemp "$(dirname "$LEGACY_HOTKEY_PARENT")/.terminal-dashboard-hotkeys.XXXXXX")"
  awk -v source="$LEGACY_HOTKEY_SOURCE" '$0 != source' "$LEGACY_HOTKEY_PARENT" > "$temporary_config"
  chmod --reference="$LEGACY_HOTKEY_PARENT" "$temporary_config"
  mv "$temporary_config" "$LEGACY_HOTKEY_PARENT"
fi

safe_link "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/tpg" \
  "$HOME/.local/bin/tpg"

safe_link "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/touchpad-action" \
  "$HOME/.local/bin/touchpad-action"

"$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/scripts/build-four-finger-tap"

safe_link "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/four-finger-tap" \
  "$HOME/.local/bin/touchpad-four-finger-tap"

FOUR_FINGER_UNIT_SOURCE="$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/systemd/touchpad-four-finger-tap.service"
FOUR_FINGER_UNIT_TARGET="$HOME/.config/systemd/user/touchpad-four-finger-tap.service"
if [[ -e "$FOUR_FINGER_UNIT_TARGET" && ! -L "$FOUR_FINGER_UNIT_TARGET" ]] && \
  ! cmp -s "$FOUR_FINGER_UNIT_SOURCE" "$FOUR_FINGER_UNIT_TARGET"; then
  if ! grep -Fxq '# TERMINAL-DASHBOARD-MANAGED' "$FOUR_FINGER_UNIT_TARGET"; then
    printf 'Refusing to replace custom systemd unit: %s\n' "$FOUR_FINGER_UNIT_TARGET" >&2
    exit 76
  fi
fi
mkdir -p "$(dirname "$FOUR_FINGER_UNIT_TARGET")"
rm -f -- "$FOUR_FINGER_UNIT_TARGET"
cp "$FOUR_FINGER_UNIT_SOURCE" "$FOUR_FINGER_UNIT_TARGET"

TOUCHPAD_CONFIG="$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.conf"
TOUCHPAD_TEMPLATE="$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/config/runtime-templates/touchpad-enabled.conf"
LEGACY_TOUCHPAD_CONFIG="$HOME/.config/hypr/hyprland/yesko-touchpad-gestures.conf"
GESTURES_CONFIG="$HOME/.config/hypr/hyprland/gestures.conf"
SOURCE_LINE="source = $TOUCHPAD_CONFIG"
USE_LUA_GESTURES=0
YESKO_HYPRLAND_CONFIG_PROVIDER=plain
if hyprctl systeminfo 2>/dev/null | grep -Fq 'configProvider: lua'; then
  USE_LUA_GESTURES=1
  YESKO_HYPRLAND_CONFIG_PROVIDER=lua
  TOUCHPAD_CONFIG="$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.lua"
  TOUCHPAD_TEMPLATE="$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/config/runtime-templates/touchpad-enabled.lua"
  GESTURES_CONFIG="$HOME/.config/hypr/hyprland/gestures.lua"
  SOURCE_LINE="dofile(\"$TOUCHPAD_CONFIG\")"
fi
export YESKO_HYPRLAND_CONFIG_PROVIDER
LEGACY_SOURCE_LINE="source = ~/.config/hypr/hyprland/yesko-touchpad-gestures.conf"
PREVIOUS_SOURCE_LINE="source = $WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/config/runtime/touchpad-gestures.conf"
LEGACY_DASHBOARD_SOURCE_LINE="source = /mnt/work/PROJECTS/YESKO-Dashboard/Text-Hotkeys/config/runtime/yesko-touchpad-gestures.conf"
MOVED_WORKSPACE_SOURCE_LINE="source = $WORKSPACE_ROOT/CLI/TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.conf"
MOVED_WORKSPACE_LUA_SOURCE_LINE="dofile(\"$WORKSPACE_ROOT/CLI/TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.lua\")"
RENAMED_WORKSPACE_SOURCE_LINE="source = $WORKSPACE_ROOT/TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.conf"
RENAMED_WORKSPACE_LUA_SOURCE_LINE="dofile(\"$WORKSPACE_ROOT/TOUCHPAD-GESTURES/config/runtime/touchpad-gestures.lua\")"

mkdir -p "$(dirname "$TOUCHPAD_CONFIG")"
if [[ ! -e "$TOUCHPAD_CONFIG" && ! -L "$TOUCHPAD_CONFIG" ]]; then
  if [[ "$USE_LUA_GESTURES" == 0 && -f "$LEGACY_TOUCHPAD_CONFIG" ]]; then
    cp "$LEGACY_TOUCHPAD_CONFIG" "$TOUCHPAD_CONFIG"
  else
    cp "$TOUCHPAD_TEMPLATE" "$TOUCHPAD_CONFIG"
  fi
fi

if [[ ! -f "$GESTURES_CONFIG" ]]; then
  printf 'Missing Hyprland gestures config: %s\n' "$GESTURES_CONFIG" >&2
  exit 74
fi

for stale_config in \
  "$GESTURES_CONFIG" \
  "$HOME/.config/hypr/hyprland/gestures.conf" \
  "$HOME/.config/hypr/hyprland/gestures.lua"; do
  [[ -f "$stale_config" ]] || continue
  for stale_source in \
    "$LEGACY_SOURCE_LINE" \
    "$PREVIOUS_SOURCE_LINE" \
    "$LEGACY_DASHBOARD_SOURCE_LINE" \
    "$MOVED_WORKSPACE_SOURCE_LINE" \
    "$MOVED_WORKSPACE_LUA_SOURCE_LINE" \
    "$RENAMED_WORKSPACE_SOURCE_LINE" \
    "$RENAMED_WORKSPACE_LUA_SOURCE_LINE"; do
    if ! grep -Fxq "$stale_source" "$stale_config"; then
      continue
    fi
    temporary_config="$(mktemp "$(dirname "$stale_config")/.terminal-dashboard-gestures.XXXXXX")"
    awk -v source="$stale_source" '$0 != source' "$stale_config" > "$temporary_config"
    chmod --reference="$stale_config" "$temporary_config"
    mv "$temporary_config" "$stale_config"
  done
done

if ! grep -Fxq "$SOURCE_LINE" "$GESTURES_CONFIG"; then
  printf '\n%s\n' "$SOURCE_LINE" >> "$GESTURES_CONFIG"
fi

rm -f -- "$LEGACY_TOUCHPAD_CONFIG"

safe_link "$WORKSPACE_ROOT/10-YOUTUBE-DOWNLOADER/bin/ytd" \
  "$HOME/.local/bin/ytd"

safe_link "$WORKSPACE_ROOT/11-BATTERY-CONTROL/bin/bat" \
  "$HOME/.local/bin/bat"

safe_link "$WORKSPACE_ROOT/13-ZUGEER-ALIGN/bin/zugeer-align" \
  "$HOME/.local/bin/zugeer-align"

safe_link "$WORKSPACE_ROOT/14-DNS-NETWORK-CONTROL/bin/dnsctl" \
  "$HOME/.local/bin/dnsctl"

safe_link "$WORKSPACE_ROOT/16-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop" \
  "$HOME/.local/bin/caelestia-reapply-wallpaper-loop"

safe_link "$WORKSPACE_ROOT/17-SUDO-SESSION-CONTROL/bin/sudo-session" \
  "$HOME/.local/bin/sudo-session"

safe_link "$WORKSPACE_ROOT/12-SYSTEM-DOCTOR/bin/doc" \
  "$HOME/.local/bin/doc"

for legacy_link in \
  "$HOME/.local/bin/hk" \
  "$HOME/.local/bin/yt" \
  "$HOME/.local/bin/100" \
  "$HOME/.local/bin/syn" \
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

"$YESKO_RUNTIME/bin/capture-hyprland-session"

systemctl --user daemon-reload
if cmp -s "$TOUCHPAD_CONFIG" "$TOUCHPAD_TEMPLATE"; then
  systemctl --user enable touchpad-four-finger-tap.service
  systemctl --user restart touchpad-four-finger-tap.service
else
  systemctl --user disable --now touchpad-four-finger-tap.service >/dev/null 2>&1 || true
fi

printf 'PASS: TERMINAL-DASHBOARD runtime links installed\n'
