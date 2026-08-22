#!/usr/bin/env bash
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

ROOT="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)"
WORKSPACE_ROOT="$(cd "$ROOT/.." && pwd)"

"$WORKSPACE_ROOT/7-YESKO-RUNTIME/scripts/build-hyprland-ipc"
"$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/scripts/build-four-finger-tap"

python3 "$ROOT/tests/verify_structure.py"
python3 "$ROOT/tests/test_shared_ui.py"
python3 "$ROOT/tests/test_session_audio.py"
python3 "$ROOT/tests/test_doctor_loading_feedback.py"
python3 "$ROOT/tests/test_ytd_shared_menu.py"
python3 "$ROOT/tests/test_resize_reflow.py"
python3 "$ROOT/tests/test_battery_menu_detail.py"
python3 "$ROOT/tests/test_own_tool_menu_details.py"
python3 "$ROOT/tests/test_other_checklist.py"
python3 "$ROOT/tests/test_hotkey_history.py"
bash "$ROOT/tests/test_hotkey_history_runner.sh"
bash "$ROOT/tests/test_hyprland_session_cache.sh"
python3 "$ROOT/tests/test_hyprland_ipc.py"
python3 "$ROOT/tests/test_dns_network_control.py"
python3 "$ROOT/tests/test_dns_dashboard_route.py"
bash "$ROOT/tests/test_sudo_session_control.sh"
python3 "$ROOT/tests/test_sudo_dashboard_route.py"
python3 "$ROOT/tests/test_caelestia_dashboard_route.py"
python3 "$ROOT/tests/test_floating_lyrics_control.py"
python3 "$ROOT/tests/test_system_doctor_health.py"
bash "$WORKSPACE_ROOT/16-WALLPAPER-CONTROL/tests/test_wallpaper_control.sh"

bash -n \
  "$ROOT/bin/yesko" \
  "$ROOT/scripts/install.sh" \
  "$WORKSPACE_ROOT/7-YESKO-RUNTIME/bin/capture-hyprland-session" \
  "$WORKSPACE_ROOT/7-YESKO-RUNTIME/scripts/build-hyprland-ipc" \
  "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/thk" \
  "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/text-hotkey" \
  "$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/cliphist-store-filter" \
  "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/tpg" \
  "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/touchpad-action" \
  "$WORKSPACE_ROOT/11-BATTERY-CONTROL/bin/bat" \
  "$WORKSPACE_ROOT/13-ZUGEER-ALIGN/bin/zugeer-align" \
  "$WORKSPACE_ROOT/14-DNS-NETWORK-CONTROL/bin/dnsctl" \
  "$WORKSPACE_ROOT/17-SUDO-SESSION-CONTROL/bin/sudo-session" \
  "$WORKSPACE_ROOT/16-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop"

"$ROOT/bin/yesko" --self-test
"$WORKSPACE_ROOT/7-YESKO-RUNTIME/bin/yesko-hypr-ipc" --self-test
"$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/thk" --self-test
"$WORKSPACE_ROOT/5-HOTKEY-TO-TEXT/bin/text-hotkey" --self-test
"$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/tpg" --self-test
"$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/tpg" --list | grep -F '"four_finger_tap"'
"$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/scripts/build-four-finger-tap"
"$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/four-finger-tap" --self-test
TOUCHPAD_DRY_RUN=1 TOUCHPAD_ACTIVE_CLASS=foot \
  "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/touchpad-action" copy | grep -Fx 'CTRL SHIFT,C'
TOUCHPAD_DRY_RUN=1 TOUCHPAD_ACTIVE_CLASS=google-chrome \
  "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/touchpad-action" paste | grep -Fx 'CTRL,V'
TOUCHPAD_DRY_RUN=1 \
  "$WORKSPACE_ROOT/6-TOUCHPAD-GESTURES/bin/touchpad-action" enter | grep -Fx ',Return'
"$WORKSPACE_ROOT/10-YOUTUBE-DOWNLOADER/bin/ytd" --self-test
"$WORKSPACE_ROOT/12-SYSTEM-DOCTOR/bin/doc" --self-test
"$WORKSPACE_ROOT/13-ZUGEER-ALIGN/bin/zugeer-align" --self-test
"$WORKSPACE_ROOT/14-DNS-NETWORK-CONTROL/bin/dnsctl" --self-test
"$WORKSPACE_ROOT/17-SUDO-SESSION-CONTROL/bin/sudo-session" --self-test
"$WORKSPACE_ROOT/16-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop" --self-test
"$WORKSPACE_ROOT/16-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop" --check
YESKO_STANDALONE_CHILD=1 "$WORKSPACE_ROOT/12-SYSTEM-DOCTOR/bin/doc"
"$WORKSPACE_ROOT/11-BATTERY-CONTROL/bin/bat" status >/dev/null

printf 'PASS: TERMINAL-DASHBOARD project-local functional tests\n'
