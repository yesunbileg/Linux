#!/usr/bin/env bash
set -euo pipefail

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
ROOT="$(cd "$(dirname "$SCRIPT_PATH")/.." && pwd)"
CORE_ROOT="$(cd "$ROOT/.." && pwd)"
WORKSPACE_ROOT="$(cd "$CORE_ROOT/.." && pwd)"
TERMINAL_HOTKEYS="$WORKSPACE_ROOT/13-TERMINA-HOTKEYS"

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

known_launcher_copy() {
  local link="$1"
  shift
  [[ -f "$link" && ! -L "$link" && $# -gt 0 ]] || return 1
  local actual
  actual="$(sha256sum "$link" | awk '{print $1}')"
  local allowed
  for allowed in "$@"; do
    if [[ "$actual" == "$allowed" ]]; then
      return 0
    fi
  done
  return 1
}

migrate_known_launcher() {
  local link="$1"
  shift
  [[ -e "$link" && ! -L "$link" ]] || return 0
  if known_launcher_copy "$link" "$@"; then
    rm -f -- "$link"
    return 0
  fi
  printf 'Refusing to replace modified launcher: %s\n' "$link" >&2
  exit 73
}

remove_retired_launcher() {
  local link="$1"
  local former_target="$2"
  shift 2
  if [[ -L "$link" ]]; then
    [[ "$(readlink -f -- "$link" 2>/dev/null || true)" == "$former_target" ]] || {
      printf 'Refusing to remove unrelated symlink: %s\n' "$link" >&2
      exit 73
    }
    rm -f -- "$link"
    return 0
  fi
  migrate_known_launcher "$link" "$@"
}

remove_numbered_phone_launcher() {
  local name="$1"
  shift
  local link="$HOME/.local/bin/$name"
  if [[ -L "$link" ]]; then
    if [[ "$(readlink -m -- "$link")" == "$TERMINAL_HOTKEYS/bin/$name" ]]; then
      rm -- "$link"
    fi
  elif known_launcher_copy "$link" "$@"; then
    rm -- "$link"
  fi
}

install_phone_launcher() {
  local target="$TERMINAL_HOTKEYS/bin/phone"
  local link="$HOME/.local/bin/phone"
  if [[ ! -f "$target" || ! -x "$target" ]]; then
    printf 'Phone launcher is unavailable: %s\n' "$target" >&2
    exit 66
  fi
  if [[ ! -L "$link" && ! -e "$link" ]]; then
    mkdir -p "$(dirname "$link")"
    ln -s -- "$target" "$link"
  elif [[ ! -L "$link" || "$(readlink -m -- "$link")" != "$target" ]]; then
    printf 'Refusing to replace unrelated phone launcher: %s\n' "$link" >&2
    exit 73
  fi

  # Accept only symlinks into this checkout or exact known YCC script copies.
  remove_numbered_phone_launcher phone1 \
    13b9e111f3801a17f7e326f9541d790f619f2fe3f5af6b01067e2c7163299cba \
    84c85e099974ff5cfccaf3a59e95bae1b6f6840bd93cfe4aed2d8265ab909876
  remove_numbered_phone_launcher phone2 \
    f0716f717601a57fbfae0edeb896c0acd22e382ffcccb823039b2f8301ff1fc6 \
    c65fc65fe43d7a6656ab04e1040a5a088241fa5a37649487cc5dbd3da02549e1
  remove_numbered_phone_launcher phone3 \
    cb39e160ebff922907db58bfc9590c6027339a020a7107f989a2f8118a0cc7ee \
    77c42da522383e8397bb122f8659ee723c7261cf5f1a3b880f86be7e509ad4ac
  remove_numbered_phone_launcher phone4 \
    247540565eddd50bf3adc7091bcfc1c0c76e92fbec6df0708026f3a7321623a0 \
    198dd2e9cb8c554f8b9263393d507e590b1ea5dea17c4edcceb8e5ae57a009e9
  remove_numbered_phone_launcher phone5 \
    a61f5bf20b0e6da6e1f39a81284c37efa4556a21161f83ddcb4303d9bc1d4125
  remove_numbered_phone_launcher phone6 \
    473e49cd7aa664f3342d88594be65ca28942776f8aaabf4f5756bc8e4997321c
}

if [[ "${1:-}" == --phone-only && $# -eq 1 ]]; then
  install_phone_launcher
  exit 0
fi

safe_link "$ROOT/bin/yesko" \
  "$HOME/.local/bin/yesko"

YESKO_RUNTIME="$CORE_ROOT/04-YESKO-RUNTIME"
"$YESKO_RUNTIME/scripts/build-hyprland-ipc"
safe_link "$YESKO_RUNTIME/bin/yesko-hypr-ipc" \
  "$HOME/.local/bin/yesko-hypr-ipc"
safe_link "$YESKO_RUNTIME/bin/capture-hyprland-session" \
  "$HOME/.local/bin/capture-hyprland-session"

safe_link "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/thk" \
  "$HOME/.local/bin/thk"

safe_link "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/text-hotkey" \
  "$HOME/.local/bin/text-hotkey"

safe_link "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/cliphist-store-filter" \
  "$HOME/.local/bin/cliphist-store-filter"

safe_link "$WORKSPACE_ROOT/02-SCREEN-TO-TEXT/bin/screen-to-text" \
  "$HOME/.local/bin/screen-to-text"

make -C "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT" all
safe_link "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/build/caps-text.so" \
  "$HOME/.local/lib/yesko-control/caps-text.so"

safe_link "$WORKSPACE_ROOT/09-MACRO-RECORDER/bin/yesko-macro" \
  "$HOME/.local/bin/yesko-macro"

safe_link "$WORKSPACE_ROOT/15-INSOMNIA/bin/insomniactl" \
  "$HOME/.local/bin/insomniactl"

ANIME_FILE_PICKER="$WORKSPACE_ROOT/11-ANIME-ENGLISH/bin/anime-learning-file-picker"
migrate_known_launcher "$HOME/.local/libexec/yesko-control/anime-learning-file-picker" \
  6950a1325c3a7a89593279c38406bb6a7158adcd2dcb09ccc22be087946f0c02
safe_link "$ANIME_FILE_PICKER" \
  "$HOME/.local/libexec/yesko-control/anime-learning-file-picker"

remove_retired_launcher "$HOME/.local/bin/on" "$TERMINAL_HOTKEYS/bin/on" \
  189622db3f1df2e0c8e8da4c1c31606bad72166957f619784421cf0f0e7596bc
remove_retired_launcher "$HOME/.local/bin/off" "$TERMINAL_HOTKEYS/bin/off" \
  200b7660f93adabba941e068a2af2ec5a61a2f2094985be069565c742adb4825
install_phone_launcher
migrate_known_launcher "$HOME/.local/bin/yesko-auto-copy-shell" \
  a18731f3ba334a4fda63c75bbe7cb3d4af8a44ba49ad6d2b25d6081f92645f80
safe_link "$TERMINAL_HOTKEYS/bin/yesko-auto-copy-shell" \
  "$HOME/.local/bin/yesko-auto-copy-shell"

Y_EDITOR="$WORKSPACE_ROOT/14-Y-EDITOR"
"$Y_EDITOR/scripts/build-y-editor"
migrate_known_launcher "$HOME/.local/bin/swappy" \
  052962f3ea543dc83f311317f0298d3a8aa0e565702b14c960a6eb011b375267
safe_link "$Y_EDITOR/bin/swappy" "$HOME/.local/bin/swappy"
safe_link "$Y_EDITOR/bin/y-editor-control" "$HOME/.local/bin/y-editor-control"

safe_link "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/config/runtime/snippets" \
  "$HOME/.config/text-hotkeys/snippets"

HOTKEY_LUA="$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua"
HYPR_USER_FILE="$HOME/.config/caelestia/hypr-user.lua"
SESSION_LUA="$YESKO_RUNTIME/hypr/session-environment.lua"
SCREENSHOT_LUA="$ROOT/hypr/screenshot-hotkeys.lua"
SCREEN_TO_TEXT_LUA="$WORKSPACE_ROOT/02-SCREEN-TO-TEXT/hypr/screen-to-text.lua"
ACTION_MACRO_LUA="$WORKSPACE_ROOT/09-MACRO-RECORDER/hypr/action-macros.lua"
SCREENSHOT_COMMENT='-- YESKO DASHBOARD: screenshot hotkeys.'
SCREEN_TO_TEXT_COMMENT='-- YESKO SCREEN-TO-TEXT: project-local OCR binding.'
ACTION_MACRO_COMMENT='-- YESKO ACTION MACROS: six timed local macro slots.'
SESSION_SOURCE_LINE="dofile(\"$SESSION_LUA\")"
HOTKEY_SOURCE_LINE="dofile(\"$HOTKEY_LUA\")"
SCREENSHOT_SOURCE_LINE="dofile(\"$SCREENSHOT_LUA\")"
SCREEN_TO_TEXT_SOURCE_LINE="dofile(\"$SCREEN_TO_TEXT_LUA\")"
ACTION_MACRO_SOURCE_LINE="dofile(\"$ACTION_MACRO_LUA\")"
mkdir -p "$(dirname "$HYPR_USER_FILE")"
touch "$HYPR_USER_FILE"
for stale_source in \
  'dofile("/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/5-HOTKEY-TO-TEXT/hypr/text-hotkeys.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/DASHBOARD/hypr/screenshot-hotkeys.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/screen-to-text/hypr/screen-to-text.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/7-YESKO-RUNTIME/hypr/session-environment.lua")' \
  'dofile("/mnt/work/PROJECTS/LINUX/YESKO-CONTROL-CENTER/CLI/hypr/screenshot-hotkeys.lua")' \
  "dofile(\"$WORKSPACE_ROOT/01-CLI-DESIGN/hypr/screenshot-hotkeys.lua\")" \
  "dofile(\"$WORKSPACE_ROOT/07-YESKO-RUNTIME/hypr/session-environment.lua\")" \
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
if ! grep -Fxq "$SCREEN_TO_TEXT_SOURCE_LINE" "$HYPR_USER_FILE"; then
  printf '\n%s\n%s\n' "$SCREEN_TO_TEXT_COMMENT" "$SCREEN_TO_TEXT_SOURCE_LINE" >> "$HYPR_USER_FILE"
fi
if ! grep -Fxq "$ACTION_MACRO_SOURCE_LINE" "$HYPR_USER_FILE"; then
  printf '\n%s\n%s\n' "$ACTION_MACRO_COMMENT" "$ACTION_MACRO_SOURCE_LINE" >> "$HYPR_USER_FILE"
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

LEGACY_FOUR_FINGER_UNIT_TARGET="$HOME/.config/systemd/user/touchpad-four-finger-tap.service"
# Keep swipe ownership in Caelestia/Hyprland and remove the obsolete reader
# that also handled three-finger actions. The replacement below observes only
# a stationary four-finger tap and leaves every native gesture/input override
# untouched.
systemctl --user disable --now touchpad-four-finger-tap.service >/dev/null 2>&1 || true
rm -f -- \
  "$HOME/.local/bin/tpg" \
  "$HOME/.local/bin/touchpad-action" \
  "$HOME/.local/bin/touchpad-four-finger-tap" \
  "$LEGACY_FOUR_FINGER_UNIT_TARGET" \
  "$HOME/.config/hypr/hyprland/yesko-touchpad-gestures.conf"

for gestures_config in \
  "$HOME/.config/hypr/hyprland/gestures.lua" \
  "$HOME/.config/hypr/hyprland/gestures.conf"; do
  [[ -f "$gestures_config" ]] || continue
  temporary_config="$(mktemp "$(dirname "$gestures_config")/.yesko-touchpad-cleanup.XXXXXX")"
  awk '!/YESKO-CONTROL-CENTER\/04-TOUCHPAD-GESTURES/ && !/touchpad-gestures\.(lua|conf)/ && !/Project-local three-finger navigation/' \
    "$gestures_config" > "$temporary_config"
  chmod --reference="$gestures_config" "$temporary_config"
  mv "$temporary_config" "$gestures_config"
done

# Keep gesture ownership in Caelestia/Hyprland. The only YCC preference is a
# native Caelestia action: three-finger up focuses the most recently used open
# special workspace. Three-finger down remains Caelestia's stock toggle. Only
# patch an unmodified upstream Lua file so unrelated user edits are preserved.
UPSTREAM_GESTURES="$HOME/.local/state/caelestia/dots/hypr/hyprland/gestures.lua"
ACTIVE_GESTURES="$HOME/.config/hypr/hyprland/gestures.lua"
UPSTREAM_THREE_FINGER_UP='hl.gesture({ fingers = vars.gestureFingers, direction = "up", action = "special", workspace_name = "special" })'
if [[ -f "$ACTIVE_GESTURES" && -f "$UPSTREAM_GESTURES" ]] && cmp -s "$ACTIVE_GESTURES" "$UPSTREAM_GESTURES"; then
  temporary_config="$(mktemp "$(dirname "$ACTIVE_GESTURES")/.yesko-native-gesture.XXXXXX")"
  awk -v stock="$UPSTREAM_THREE_FINGER_UP" '
    $0 == stock {
      print "hl.gesture({"
      print "    fingers   = vars.gestureFingers,"
      print "    direction = \"up\","
      print "    action    = function()"
      print "        hl.exec_cmd(\"caelestia shell hypr cycleSpecialWorkspace previous\")"
      print "    end,"
      print "})"
      next
    }
    { print }
  ' "$ACTIVE_GESTURES" > "$temporary_config"
  chmod --reference="$ACTIVE_GESTURES" "$temporary_config"
  mv "$temporary_config" "$ACTIVE_GESTURES"
fi

FOUR_FINGER_OCR="$WORKSPACE_ROOT/04-TOUCHPAD-GESTURES"
"$FOUR_FINGER_OCR/scripts/build-four-finger-ocr"
safe_link "$FOUR_FINGER_OCR/bin/four-finger-ocr" \
  "$HOME/.local/bin/yesko-four-finger-ocr"
safe_link "$FOUR_FINGER_OCR/systemd/yesko-four-finger-ocr.service" \
  "$HOME/.config/systemd/user/yesko-four-finger-ocr.service"
systemctl --user daemon-reload
systemctl --user enable --now yesko-four-finger-ocr.service

safe_link "$WORKSPACE_ROOT/06-BATTERY-CONTROL/bin/bat" \
  "$HOME/.local/bin/bat"

safe_link "$CORE_ROOT/05-SYSTEM-DOCTOR/06-DNS-NETWORK-CONTROL/bin/dnsctl" \
  "$HOME/.local/bin/dnsctl"

# Retired wallpaper patch launchers must not reapply custom Caelestia code.
for retired in "$HOME/.local/bin/caelestia-reapply-wallpaper-loop" "$HOME/.local/bin/caelestia-live-wallpaper"; do
  [[ ! -L "$retired" ]] || rm -- "$retired"
done

safe_link "$CORE_ROOT/05-SYSTEM-DOCTOR/bin/doc" \
  "$HOME/.local/bin/doc"

for legacy_link in \
  "$HOME/.local/bin/hk" \
  "$HOME/.local/bin/yt" \
  "$HOME/.local/bin/ytd" \
  "$HOME/.local/bin/100" \
  "$HOME/.local/bin/syn" \
  "$HOME/.local/bin/zugeer-align" \
  "$HOME/.local/bin/sudo-session" \
  "$HOME/.local/bin/yesko-touchpad-action" \
  "$HOME/.local/lib/yesko/dashboard.py" \
  "$HOME/.local/lib/yesko/hotkey.py"; do
  if [[ -L "$legacy_link" ]]; then
    rm -f -- "$legacy_link"
  fi
done
rmdir "$HOME/.local/lib/yesko" 2>/dev/null || true

# Keep the shared session cache aware of the active Hyprland provider. This is
# runtime metadata only; gesture definitions remain owned by Caelestia.
YESKO_HYPRLAND_CONFIG_PROVIDER=plain
if hyprctl systeminfo 2>/dev/null | grep -Fq 'configProvider: lua'; then
  YESKO_HYPRLAND_CONFIG_PROVIDER=lua
fi
export YESKO_HYPRLAND_CONFIG_PROVIDER

hyprctl reload
if hyprctl configerrors | grep -q .; then
  printf 'Hyprland rejected the gesture configuration.\n' >&2
  exit 75
fi

"$YESKO_RUNTIME/bin/capture-hyprland-session"

printf 'PASS: TERMINAL-DASHBOARD runtime links installed\n'
