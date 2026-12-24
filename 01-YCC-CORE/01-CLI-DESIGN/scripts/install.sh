#!/usr/bin/env bash
set -euo pipefail

SCRIPT_PATH="$(readlink -f -- "${BASH_SOURCE[0]}")"
ROOT="$(cd "$(dirname "$SCRIPT_PATH")/.." && pwd)"
CORE_ROOT="$(cd "$ROOT/.." && pwd)"
WORKSPACE_ROOT="$(cd "$CORE_ROOT/.." && pwd)"
TERMINAL_HOTKEYS="$WORKSPACE_ROOT/09-TERMINAL-HOTKEYS"

# Prepare builds, config files and the operation list without touching live
# launchers, config or user services. The rollback directory is private.
transaction="$(mktemp -d)"
declare -a destinations=() applied=()
declare -A operation=() replacement=() originals=() migrated=()
services_changed=false
new_unit_touched=false
reload_attempted=false
legacy_touched=false
legacy_enabled=false
legacy_active=false
replacement_unit=yesko-four-finger-ocr.service
legacy_unit=touchpad-four-finger-tap.service
new_enabled=false
new_active=false
pending_path=""
pending_dir=""

exists() { [[ -e "$1" || -L "$1" ]]; }

# Stage each replacement on its own filesystem so rename is atomic.
replace_path() {
  local source="$1" destination="$2"
  pending_dir="$(mktemp -d "$(dirname "$destination")/.yesko-install.XXXXXX")" || return
  pending_path="$pending_dir/prepared"
  if ! cp -a -- "$source" "$pending_path" || ! mv -Tf -- "$pending_path" "$destination"; then
    rm -f -- "$pending_path"
    rmdir -- "$pending_dir"
    pending_path=""; pending_dir=""
    return 1
  fi
  pending_path=""
  rmdir -- "$pending_dir" || return
  pending_dir=""
}

cleanup() {
  local status="$?" failure=0 i path
  trap - EXIT
  trap '' INT TERM HUP
  set +e
  [[ -z "$pending_path" ]] || rm -f -- "$pending_path"
  [[ -z "$pending_dir" ]] || rmdir -- "$pending_dir"
  pending_path=""; pending_dir=""
  if (( status != 0 )); then
    if "$new_unit_touched"; then
      # Stop/disable newly added state while the staged unit still exists.
      "$new_active" || systemctl --user stop "$replacement_unit" >/dev/null || failure=1
      "$new_enabled" || systemctl --user disable "$replacement_unit" >/dev/null || failure=1
    fi
    for (( i=${#applied[@]}-1; i>=0; i-- )); do
      path="${applied[i]}"
      if [[ -v 'originals[$path]' ]]; then
        replace_path "${originals[$path]}" "$path" || failure=1
      else
        rm -f -- "$path" || failure=1
      fi
    done
    if "$services_changed"; then
      systemctl --user daemon-reload || failure=1
      if "$new_unit_touched" && "$new_active"; then
        systemctl --user restart "$replacement_unit" >/dev/null || failure=1
      fi
      if "$legacy_touched"; then
        if "$legacy_enabled"; then
          systemctl --user enable "$legacy_unit" >/dev/null || failure=1
        fi
        if "$legacy_active"; then
          systemctl --user start "$legacy_unit" >/dev/null || failure=1
        fi
      fi
    fi
    if "$reload_attempted"; then
      hyprctl reload >/dev/null || failure=1
    fi
    if (( failure != 0 )); then
      printf 'Installer rollback incomplete; previous files retained at %s\n' "$transaction" >&2
      exit "$status"
    fi
  fi
  rm -rf -- "$transaction"
  exit "$status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

queue() {
  local kind="$1" path="$2" source="${3:-}"
  [[ -v 'operation[$path]' ]] || destinations+=("$path")
  operation["$path"]="$kind"
  replacement["$path"]="$source"
}

safe_link() {
  local target="$1" link="$2" staged
  [[ -e "$target" || ( "${operation[$target]:-}" == replace && -f "${replacement[$target]:-}" ) ]] || {
    printf 'Missing installer target: %s\n' "$target" >&2
    exit 69
  }
  if [[ -e "$link" && ! -L "$link" && ! -v 'migrated[$link]' ]]; then
    printf 'Refusing to replace regular file: %s\n' "$link" >&2
    exit 73
  fi
  staged="$transaction/link-${#destinations[@]}"
  ln -s -- "$target" "$staged"
  queue replace "$link" "$staged"
}

migrate_known_launcher() {
  local link="$1"
  shift
  [[ -e "$link" && ! -L "$link" ]] || return 0
  local actual allowed
  actual="$(sha256sum -- "$link" | awk '{print $1}')"
  for allowed in "$@"; do
    if [[ "$actual" == "$allowed" ]]; then
      migrated["$link"]=true
      queue remove "$link"
      return 0
    fi
  done
  printf 'Refusing to replace modified launcher: %s\n' "$link" >&2
  exit 73
}

remove_retired_launcher() {
  local link="$1" former_target="$2"
  shift 2
  if [[ -L "$link" ]]; then
    [[ "$(readlink -m -- "$link")" == "$former_target" ]] || return 0
    queue remove "$link"
  elif [[ -f "$link" ]]; then
    local actual allowed
    actual="$(sha256sum -- "$link" | awk '{print $1}')"
    for allowed in "$@"; do
      if [[ "$actual" == "$allowed" ]]; then
        queue remove "$link"
        break
      fi
    done
  fi
}

remove_owned_legacy_link() {
  local path="$1" target
  [[ -L "$path" ]] || return 0
  target="$(readlink -m -- "$path")"
  local name="${path##*/}"
  case "$target" in
    "$WORKSPACE_ROOT/"*"/$name"|/mnt/work/PROJECTS/LINUX/TERMINAL-DASHBOARD/*"/$name")
      queue remove "$path" ;;
  esac
}

stage_config() {
  local original="$1" staged="$2"
  if [[ -L "$original" || ( -e "$original" && ! -f "$original" ) ]]; then
    printf 'Refusing non-regular config destination: %s\n' "$original" >&2
    exit 73
  fi
  if [[ -f "$original" ]]; then
    cp -p -- "$original" "$staged"
  else
    touch "$staged"
  fi
}

remove_numbered_phone_launcher() {
  local name="$1"
  shift
  remove_retired_launcher "$HOME/.local/bin/$name" "$TERMINAL_HOTKEYS/bin/$name" "$@"
}

install_phone_launcher() {
  local target="$TERMINAL_HOTKEYS/bin/phone"
  local link="$HOME/.local/bin/phone"
  if [[ ! -f "$target" || ! -x "$target" ]]; then
    printf 'Phone launcher is unavailable: %s\n' "$target" >&2
    exit 66
  fi
  if [[ -L "$link" ]]; then
    if [[ "$(readlink -m -- "$link")" != "$target" ]]; then
      printf 'Refusing to replace unrelated phone launcher: %s\n' "$link" >&2
      exit 73
    fi
  elif [[ -e "$link" ]]; then
    printf 'Refusing to replace unrelated phone launcher: %s\n' "$link" >&2
    exit 73
  else
    safe_link "$target" "$link"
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

snapshot_operations() {
  # All operations must have rollback copies before the first apply.
  for path in "${destinations[@]}"; do
    if exists "$path"; then
      if [[ ! -L "$path" && ! -f "$path" ]]; then
        printf 'Refusing non-file destination: %s\n' "$path" >&2
        exit 73
      fi
      originals["$path"]="$transaction/original-${#originals[@]}"
      cp -a -- "$path" "${originals[$path]}"
    fi
  done
}

apply_operations() {
  for path in "${destinations[@]}"; do
    applied+=("$path")
    if [[ "${operation[$path]}" == remove ]]; then
      rm -f -- "$path"
    else
      mkdir -p "$(dirname "$path")"
      replace_path "${replacement[$path]}" "$path"
    fi
  done
}

if [[ "${1:-}" == --phone-only && $# -eq 1 ]]; then
  install_phone_launcher
  snapshot_operations
  apply_operations
  exit 0
fi

for tool in make systemctl hyprctl meson; do
  command -v "$tool" >/dev/null || {
    printf 'Missing required installer tool: %s\n' "$tool" >&2
    exit 69
  }
done
systemctl --user show-environment >/dev/null
hyprctl systeminfo >/dev/null
YESKO_RUNTIME="$CORE_ROOT/04-YESKO-RUNTIME"
Y_EDITOR="$WORKSPACE_ROOT/10-Y-EDITOR"
FOUR_FINGER_OCR="$WORKSPACE_ROOT/04-TOUCHPAD-GESTURES"
"$YESKO_RUNTIME/scripts/build-hyprland-ipc"
make -C "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT" all
gesture_stage="$transaction/four-finger-ocr"
"$FOUR_FINGER_OCR/scripts/build-four-finger-ocr" --output "$gesture_stage"
[[ -f "$gesture_stage" && ! -L "$gesture_stage" && -x "$gesture_stage" ]] || exit 69
queue replace "$FOUR_FINGER_OCR/bin/four-finger-ocr" "$gesture_stage"
HOME="$transaction/editor-home" XDG_CACHE_HOME="$transaction/editor-cache" "$Y_EDITOR/scripts/build-y-editor"
editor_stage="$transaction/editor-home/.local/bin/y-editor"
[[ -f "$editor_stage" && ! -L "$editor_stage" ]] || {
  printf 'Y Editor build produced no staged executable.\n' >&2
  exit 69
}
queue replace "$HOME/.local/bin/y-editor" "$editor_stage"

safe_link "$ROOT/bin/yesko" \
  "$HOME/.local/bin/yesko"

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

safe_link "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/build/caps-text.so" \
  "$HOME/.local/lib/yesko-control/caps-text.so"

safe_link "$WORKSPACE_ROOT/07-MACRO-RECORDER/bin/yesko-macro" \
  "$HOME/.local/bin/yesko-macro"

remove_retired_launcher "$HOME/.local/bin/insomniactl" "$WORKSPACE_ROOT/15-INSOMNIA/bin/insomniactl"

ANIME_FILE_PICKER="$WORKSPACE_ROOT/08-ANIME-ENGLISH/bin/anime-learning-file-picker"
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
safe_link "$(readlink -f -- "$TERMINAL_HOTKEYS/bin/yesko-auto-copy-shell")" \
  "$HOME/.local/bin/yesko-auto-copy-shell"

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
ACTION_MACRO_LUA="$WORKSPACE_ROOT/07-MACRO-RECORDER/hypr/action-macros.lua"
SCREENSHOT_COMMENT='-- YESKO DASHBOARD: screenshot hotkeys.'
SCREEN_TO_TEXT_COMMENT='-- YESKO SCREEN-TO-TEXT: project-local OCR binding.'
ACTION_MACRO_COMMENT='-- YESKO ACTION MACROS: six timed local macro slots.'
SESSION_SOURCE_LINE="dofile(\"$SESSION_LUA\")"
HOTKEY_SOURCE_LINE="dofile(\"$HOTKEY_LUA\")"
SCREENSHOT_SOURCE_LINE="dofile(\"$SCREENSHOT_LUA\")"
SCREEN_TO_TEXT_SOURCE_LINE="dofile(\"$SCREEN_TO_TEXT_LUA\")"
ACTION_MACRO_SOURCE_LINE="dofile(\"$ACTION_MACRO_LUA\")"
HYPR_USER_DESTINATION="$HYPR_USER_FILE"
HYPR_USER_FILE="$transaction/hypr-user.lua"
stage_config "$HYPR_USER_DESTINATION" "$HYPR_USER_FILE"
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
queue replace "$HYPR_USER_DESTINATION" "$HYPR_USER_FILE"

# The Lua provider above is the canonical hotkey source. Remove only the
# obsolete plain-Hyprland include that routes keys to legacy action IDs.
LEGACY_HOTKEY_PARENT="$HOME/.config/hypr/hyprland/keybinds.conf"
LEGACY_HOTKEY_SOURCE="source = $HOME/.config/hypr/hyprland/text-hotkeys.conf"
if [[ -f "$LEGACY_HOTKEY_PARENT" ]] && grep -Fxq "$LEGACY_HOTKEY_SOURCE" "$LEGACY_HOTKEY_PARENT"; then
  temporary_config="$transaction/legacy-hotkeys.conf"
  stage_config "$LEGACY_HOTKEY_PARENT" "$temporary_config"
  awk -v source="$LEGACY_HOTKEY_SOURCE" '$0 != source' "$LEGACY_HOTKEY_PARENT" > "$temporary_config"
  queue replace "$LEGACY_HOTKEY_PARENT" "$temporary_config"
fi

LEGACY_FOUR_FINGER_UNIT_TARGET="$HOME/.config/systemd/user/touchpad-four-finger-tap.service"
# Keep swipe ownership in Caelestia/Hyprland and remove the obsolete reader
# that also handled three-finger actions. The replacement below observes only
# a stationary four-finger tap and leaves every native gesture/input override
# untouched.
for legacy_path in \
  "$HOME/.local/bin/tpg" \
  "$HOME/.local/bin/touchpad-action" \
  "$HOME/.local/bin/touchpad-four-finger-tap" \
  "$LEGACY_FOUR_FINGER_UNIT_TARGET" \
  "$HOME/.config/hypr/hyprland/yesko-touchpad-gestures.conf"; do
  remove_owned_legacy_link "$legacy_path"
done

for gestures_config in \
  "$HOME/.config/hypr/hyprland/gestures.lua" \
  "$HOME/.config/hypr/hyprland/gestures.conf"; do
  [[ -f "$gestures_config" ]] || continue
  if ! grep -Eq 'YESKO-CONTROL-CENTER/04-TOUCHPAD-GESTURES|touchpad-gestures\.(lua|conf)|Project-local three-finger navigation' "$gestures_config"; then
    continue
  fi
  temporary_config="$transaction/$(basename "$gestures_config")"
  stage_config "$gestures_config" "$temporary_config"
  awk '!/YESKO-CONTROL-CENTER\/04-TOUCHPAD-GESTURES/ && !/touchpad-gestures\.(lua|conf)/ && !/Project-local three-finger navigation/' \
    "$gestures_config" > "$temporary_config"
  queue replace "$gestures_config" "$temporary_config"
done

# Keep gesture ownership in Caelestia/Hyprland. The only YCC preference is a
# native Caelestia action: three-finger up focuses the most recently used open
# special workspace. Three-finger down remains Caelestia's stock toggle. Only
# patch an unmodified upstream Lua file so unrelated user edits are preserved.
UPSTREAM_GESTURES="$HOME/.local/state/caelestia/dots/hypr/hyprland/gestures.lua"
ACTIVE_GESTURES="$HOME/.config/hypr/hyprland/gestures.lua"
UPSTREAM_THREE_FINGER_UP='hl.gesture({ fingers = vars.gestureFingers, direction = "up", action = "special", workspace_name = "special" })'
if [[ -f "$ACTIVE_GESTURES" && -f "$UPSTREAM_GESTURES" ]] && cmp -s "$ACTIVE_GESTURES" "$UPSTREAM_GESTURES"; then
  temporary_config="$transaction/native-gestures.lua"
  stage_config "$ACTIVE_GESTURES" "$temporary_config"
  gesture_input="${replacement[$ACTIVE_GESTURES]:-$ACTIVE_GESTURES}"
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
  ' "$gesture_input" > "$temporary_config"
  queue replace "$ACTIVE_GESTURES" "$temporary_config"
fi

safe_link "$FOUR_FINGER_OCR/bin/four-finger-ocr" \
  "$HOME/.local/bin/yesko-four-finger-ocr"
safe_link "$FOUR_FINGER_OCR/systemd/yesko-four-finger-ocr.service" \
  "$HOME/.config/systemd/user/yesko-four-finger-ocr.service"

safe_link "$WORKSPACE_ROOT/05-BATTERY-CONTROL/bin/bat" \
  "$HOME/.local/bin/bat"

safe_link "$CORE_ROOT/05-SYSTEM-DOCTOR/06-DNS-NETWORK-CONTROL/bin/dnsctl" \
  "$HOME/.local/bin/dnsctl"

# Retired wallpaper patch launchers must not reapply custom Caelestia code.
for retired in "$HOME/.local/bin/caelestia-reapply-wallpaper-loop" "$HOME/.local/bin/caelestia-live-wallpaper"; do
  remove_owned_legacy_link "$retired"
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
  remove_owned_legacy_link "$legacy_link"
done

# Keep the shared session cache aware of the active Hyprland provider. This is
# runtime metadata only; gesture definitions remain owned by Caelestia.
YESKO_HYPRLAND_CONFIG_PROVIDER=plain
if hyprctl systeminfo 2>/dev/null | grep -Fq 'configProvider: lua'; then
  YESKO_HYPRLAND_CONFIG_PROVIDER=lua
fi
export YESKO_HYPRLAND_CONFIG_PROVIDER

snapshot_operations

if systemctl --user is-enabled --quiet "$replacement_unit"; then new_enabled=true; fi
if systemctl --user is-active --quiet "$replacement_unit"; then new_active=true; fi
if [[ "${operation[$LEGACY_FOUR_FINGER_UNIT_TARGET]:-}" == remove ]]; then
  if systemctl --user is-enabled --quiet "$legacy_unit"; then legacy_enabled=true; fi
  if systemctl --user is-active --quiet "$legacy_unit"; then legacy_active=true; fi
  legacy_touched=true
  services_changed=true
  if "$legacy_active" || "$legacy_enabled"; then
    systemctl --user disable --now "$legacy_unit"
  fi
fi

apply_operations

reload_attempted=true
hyprctl reload
config_errors="$(hyprctl configerrors)"
if [[ -n "$config_errors" ]]; then
  printf 'Hyprland rejected the gesture configuration.\n' >&2
  exit 75
fi
services_changed=true
systemctl --user daemon-reload
new_unit_touched=true
systemctl --user enable --now "$replacement_unit"
if "$new_active"; then
  systemctl --user restart "$replacement_unit"
fi
"$FOUR_FINGER_OCR/scripts/build-four-finger-ocr" --verify-live
"$YESKO_RUNTIME/bin/capture-hyprland-session"

printf 'PASS: TERMINAL-DASHBOARD runtime links installed\n'
