#!/usr/bin/env bash
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

ROOT="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)"
CORE_ROOT="$(cd "$ROOT/.." && pwd)"
WORKSPACE_ROOT="$(cd "$CORE_ROOT/.." && pwd)"

"$CORE_ROOT/04-YESKO-RUNTIME/scripts/build-hyprland-ipc"

python3 "$ROOT/tests/verify_structure.py"
python3 "$ROOT/tests/test_shared_ui.py"
python3 "$ROOT/tests/test_session_audio.py"
python3 "$ROOT/tests/test_doctor_loading_feedback.py"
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
python3 "$ROOT/tests/test_caelestia_dashboard_route.py"
python3 "$ROOT/tests/test_system_doctor_health.py"
bash "$WORKSPACE_ROOT/07-WALLPAPER-CONTROL/tests/test_wallpaper_control.sh"

bash -n \
  "$ROOT/bin/yesko" \
  "$ROOT/scripts/install.sh" \
  "$CORE_ROOT/04-YESKO-RUNTIME/bin/capture-hyprland-session" \
  "$CORE_ROOT/04-YESKO-RUNTIME/scripts/build-hyprland-ipc" \
  "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/thk" \
  "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/text-hotkey" \
  "$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/cliphist-store-filter" \
  "$WORKSPACE_ROOT/06-BATTERY-CONTROL/bin/bat" \
  "$CORE_ROOT/05-SYSTEM-DOCTOR/06-DNS-NETWORK-CONTROL/bin/dnsctl" \
  "$WORKSPACE_ROOT/07-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop"

"$ROOT/bin/yesko" --self-test
"$CORE_ROOT/04-YESKO-RUNTIME/bin/yesko-hypr-ipc" --self-test
"$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/thk" --self-test
"$WORKSPACE_ROOT/03-HOTKEY-TO-TEXT/bin/text-hotkey" --self-test
"$CORE_ROOT/05-SYSTEM-DOCTOR/bin/doc" --self-test
"$CORE_ROOT/05-SYSTEM-DOCTOR/06-DNS-NETWORK-CONTROL/bin/dnsctl" --self-test
"$WORKSPACE_ROOT/07-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop" --self-test
"$WORKSPACE_ROOT/07-WALLPAPER-CONTROL/bin/caelestia-reapply-wallpaper-loop" --check
YESKO_STANDALONE_CHILD=1 "$CORE_ROOT/05-SYSTEM-DOCTOR/bin/doc"
"$WORKSPACE_ROOT/06-BATTERY-CONTROL/bin/bat" status >/dev/null

printf 'PASS: TERMINAL-DASHBOARD project-local functional tests\n'
