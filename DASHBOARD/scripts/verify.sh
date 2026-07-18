#!/usr/bin/env bash
set -euo pipefail
export PYTHONDONTWRITEBYTECODE=1

ROOT="$(cd "$(dirname "$(readlink -f -- "${BASH_SOURCE[0]}")")/.." && pwd)"
WORKSPACE_ROOT="$(cd "$ROOT/.." && pwd)"

python3 "$ROOT/tests/verify_structure.py"
python3 "$ROOT/tests/test_resize_reflow.py"

bash -n \
  "$ROOT/bin/yesko" \
  "$ROOT/scripts/install.sh" \
  "$WORKSPACE_ROOT/TERMINAL-HOTKEYS/bin/thk" \
  "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/tpg" \
  "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/touchpad-action" \
  "$WORKSPACE_ROOT/BATTERY-CONTROL/bin/bat"

"$ROOT/bin/yesko" --self-test
"$WORKSPACE_ROOT/TERMINAL-HOTKEYS/bin/thk" --self-test
"$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/tpg" --self-test
"$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/tpg" --list | grep -F '"four_finger_tap"'
"$WORKSPACE_ROOT/TOUCHPAD-GESTURES/scripts/build-four-finger-tap"
"$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/four-finger-tap" --self-test
TOUCHPAD_DRY_RUN=1 TOUCHPAD_ACTIVE_CLASS=foot \
  "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/touchpad-action" copy | grep -Fx 'CTRL SHIFT,C'
TOUCHPAD_DRY_RUN=1 TOUCHPAD_ACTIVE_CLASS=google-chrome \
  "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/touchpad-action" paste | grep -Fx 'CTRL,V'
TOUCHPAD_DRY_RUN=1 \
  "$WORKSPACE_ROOT/TOUCHPAD-GESTURES/bin/touchpad-action" enter | grep -Fx ',Return'
"$WORKSPACE_ROOT/YOUTUBE-DOWNLOADER/bin/ytd" --self-test
"$WORKSPACE_ROOT/SYSTEM-DOCTOR/bin/doc" --self-test
"$WORKSPACE_ROOT/BATTERY-CONTROL/bin/bat" status >/dev/null

printf 'PASS: TERMINAL-DASHBOARD project-local functional tests\n'
