#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)"
HELPER="$ROOT/systemd/yesko-battery-auto-switch"
BAT="$ROOT/bin/bat"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

BATTERY_DIR="$TMP/BAT0"
STATE_DIR="$TMP/state"
STATE_FILE="$STATE_DIR/charge-100.env"
FAKE_BIN="$TMP/bin"
TIMER_STATE="$TMP/timer-state"
TIMER_LOG="$TMP/timer-log"
UNIT_DIR="$TMP/units"
mkdir -p "$BATTERY_DIR"
mkdir -p "$STATE_DIR"
mkdir -p "$FAKE_BIN"
mkdir -p "$UNIT_DIR"
printf '95\n' > "$BATTERY_DIR/charge_control_start_threshold"
printf '100\n' > "$BATTERY_DIR/charge_control_end_threshold"
printf '100\n' > "$BATTERY_DIR/capacity"
printf 'Charging\n' > "$BATTERY_DIR/status"

cat > "$STATE_FILE" <<'EOF'
SAFE_START=75
SAFE_END=80
AUTO_SWITCH=0
EOF

cat > "$FAKE_BIN/systemctl" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
case "$1" in
  cat) exit 0 ;;
  daemon-reload) exit 0 ;;
  is-active)
    [[ "$(<"$YESKO_TEST_TIMER_STATE")" == active ]]
    ;;
  enable)
    [[ "${YESKO_TEST_TIMER_MODE:-}" != fail ]] || exit 3
    [[ "${YESKO_TEST_TIMER_MODE:-}" != inactive ]] || exit 0
    printf 'active\n' > "$YESKO_TEST_TIMER_STATE"
    printf 'enable --now\n' >> "$YESKO_TEST_TIMER_LOG"
    ;;
  disable)
    printf 'inactive\n' > "$YESKO_TEST_TIMER_STATE"
    printf 'disable --now\n' >> "$YESKO_TEST_TIMER_LOG"
    ;;
  *) exit 2 ;;
esac
EOF
cat > "$FAKE_BIN/install" <<'EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${YESKO_TEST_TIMER_MODE:-}" != install-fail ]] || exit 1
cp -- "$2" "$YESKO_TEST_UNIT_DIR/${3##*/}"
EOF
chmod +x "$FAKE_BIN/systemctl" "$FAKE_BIN/install"
printf 'inactive\n' > "$TIMER_STATE"
manual_no_change="$(YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE" YESKO_BATTERY_AUTO_SWITCH_TEST=1 "$HELPER")"
[[ -z "$manual_no_change" ]]
[[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" == 95 ]]
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 100 ]]

sed -i 's/^AUTO_SWITCH=0$/AUTO_SWITCH=1/' "$STATE_FILE"
output="$(YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE" YESKO_BATTERY_AUTO_SWITCH_TEST=1 "$HELPER")"
[[ "$output" == 'SWITCHED: 100% reached -> 75%/80% protection' ]]
[[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" == 75 ]]
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 80 ]]
grep -Fqx 'AUTO_SWITCH=0' "$STATE_FILE"

no_change="$(YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE" YESKO_BATTERY_AUTO_SWITCH_TEST=1 "$HELPER")"
[[ -z "$no_change" ]]

printf '100\n' > "$BATTERY_DIR/charge_control_end_threshold"
sed -i 's/^AUTO_SWITCH=1$/AUTO_SWITCH=0/' "$STATE_FILE"
status="$(BATTERY_DIR="$BATTERY_DIR" BATTERY_STATE_DIR="$STATE_DIR" "$BAT" status)"
grep -Fqx 'auto switch: off (manual 100% mode)' <<<"$status"
sed -i 's/^AUTO_SWITCH=0$/AUTO_SWITCH=1/' "$STATE_FILE"
status="$(BATTERY_DIR="$BATTERY_DIR" BATTERY_STATE_DIR="$STATE_DIR" "$BAT" status)"
grep -Fqx 'auto switch: armed (at 100%: notify, then set 75%/80%)' <<<"$status"

run_bat() {
  PATH="$FAKE_BIN:$PATH" \
    YESKO_TEST_TIMER_STATE="$TIMER_STATE" \
    YESKO_TEST_TIMER_LOG="$TIMER_LOG" \
    YESKO_TEST_UNIT_DIR="$UNIT_DIR" \
    BATTERY_DIR="$BATTERY_DIR" \
    BATTERY_STATE_DIR="$STATE_DIR" \
    "$BAT" "$@"
}

printf '75\n' > "$BATTERY_DIR/charge_control_start_threshold"
printf '80\n' > "$BATTERY_DIR/charge_control_end_threshold"
sed -i 's/^AUTO_SWITCH=1$/AUTO_SWITCH=0/' "$STATE_FILE"
printf 'Environment=YESKO_BATTERY_STATE_FILE=/old-checkout/charge-100.env\n' \
  > "$UNIT_DIR/yesko-battery-auto-switch.service"
run_bat auto >/dev/null
grep -Fqx "Environment=YESKO_BATTERY_STATE_FILE=$STATE_FILE" \
  "$UNIT_DIR/yesko-battery-auto-switch.service"
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 100 ]]
grep -Fqx 'AUTO_SWITCH=1' "$STATE_FILE"
grep -Fqx 'enable --now' "$TIMER_LOG"

run_bat off >/dev/null
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 80 ]]
grep -Fqx 'AUTO_SWITCH=0' "$STATE_FILE"
grep -Fqx 'disable --now' "$TIMER_LOG"

run_bat on >/dev/null
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 100 ]]
grep -Fqx 'AUTO_SWITCH=0' "$STATE_FILE"
[[ "$(tail -n 1 "$TIMER_LOG")" == 'disable --now' ]]

for mode in install-fail fail inactive; do
  run_bat off >/dev/null
  if YESKO_TEST_TIMER_MODE="$mode" run_bat auto >"$TMP/failed-auto" 2>&1; then
    printf 'FAIL: auto returned success despite %s timer\n' "$mode" >&2
    exit 1
  fi
  if [[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" != 75 ||
        "$(<"$BATTERY_DIR/charge_control_end_threshold")" != 80 ]] ||
     ! grep -Fqx 'AUTO_SWITCH=0' "$STATE_FILE"; then
    printf 'FAIL: %s timer left thresholds or auto state changed\n' "$mode" >&2
    exit 1
  fi
done

# Simulate a driver that accepts the end-threshold write but does not apply it.
# The first (start-threshold) write succeeds; verify the whole operation rolls back.
(
  printf() {
    if [[ "$*" == '%s\n 100' && "$(readlink "/proc/$$/fd/1")" == "$YESKO_IGNORED_THRESHOLD" ]]; then
      builtin printf '%s\n' 80
    else
      builtin printf "$@"
    fi
  }
  export -f printf
  export YESKO_IGNORED_THRESHOLD="$BATTERY_DIR/charge_control_end_threshold"
  if run_bat auto >"$TMP/readback" 2>&1; then
    builtin printf 'FAIL: auto returned success without verifying the threshold readback\n' >&2
    exit 1
  fi
)
[[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" == 75 ]]
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 80 ]]
[[ "$(<"$TIMER_STATE")" == inactive ]]
grep -Fqx 'AUTO_SWITCH=0' "$STATE_FILE"

# Dell retains the numeric thresholds even in Standard mode, where they are ignored.
(
  export YESKO_TEST_CHARGE_TYPES="$BATTERY_DIR/charge_types"
  printf 'Trickle Fast [Standard] Adaptive Custom\n' > "$YESKO_TEST_CHARGE_TYPES"
  status="$(run_bat status)"
  grep -Fqx 'auto switch: standby (saved thresholds are inactive)' <<<"$status"

  printf() {
    local shell_pid="$BASHPID"
    if [[ "$*" == '%s\n Custom' || "$*" == 'Custom\n' ]] &&
       [[ "$(readlink "/proc/$shell_pid/fd/1")" == "$YESKO_TEST_CHARGE_TYPES" ]]; then
      if [[ "${YESKO_TEST_IGNORE_CUSTOM:-}" == "1" ]]; then
        builtin printf 'Trickle Fast [Standard] Adaptive Custom\n'
      else
        builtin printf 'Trickle Fast Standard Adaptive [Custom]\n'
        if [[ "${YESKO_TEST_RESET_THRESHOLDS:-}" == 1 ]]; then
          builtin printf '95\n' > "$YESKO_TEST_BATTERY_DIR/charge_control_start_threshold"
          builtin printf '100\n' > "$YESKO_TEST_BATTERY_DIR/charge_control_end_threshold"
        fi
      fi
    else
      builtin printf "$@"
    fi
  }
  export -f printf

  if YESKO_TEST_IGNORE_CUSTOM=1 run_bat off >"$TMP/ignored-custom" 2>&1; then
    printf 'FAIL: Safe returned success without activating Custom mode\n' >&2
    exit 1
  fi
  status="$(run_bat off)"
  grep -Fqx 'firmware charging mode: Custom' <<<"$status"
  grep -Fqx 'thresholds: start 75%, stop 80%' <<<"$status"

  # A mode transition may invalidate the earlier numeric readback.
  # Never report Safe success unless the final combined state is 75/80 + Custom.
  printf 'Trickle Fast [Standard] Adaptive Custom\n' > "$YESKO_TEST_CHARGE_TYPES"
  export YESKO_TEST_BATTERY_DIR="$BATTERY_DIR"
  if YESKO_TEST_RESET_THRESHOLDS=1 run_bat off >"$TMP/reset-thresholds" 2>&1; then
    if [[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" != 75 ||
          "$(<"$BATTERY_DIR/charge_control_end_threshold")" != 80 ]]; then
      builtin printf 'FAIL: Safe reported success after firmware reset its thresholds\n' >&2
      exit 1
    fi
  fi
  run_bat off >/dev/null

  run_bat auto >/dev/null
  printf 'Trickle Fast [Standard] Adaptive Custom\n' > "$YESKO_TEST_CHARGE_TYPES"
  export YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE"
  export YESKO_BATTERY_AUTO_SWITCH_TEST=1
  if YESKO_TEST_IGNORE_CUSTOM=1 "$HELPER" >"$TMP/ignored-auto-custom" 2>&1; then
    printf 'FAIL: Auto reported protection without activating Custom mode\n' >&2
    exit 1
  fi
  grep -Fqx 'AUTO_SWITCH=1' "$STATE_FILE"
  "$HELPER" >/dev/null
  grep -Fqx 'Trickle Fast Standard Adaptive [Custom]' "$YESKO_TEST_CHARGE_TYPES"
  grep -Fqx 'AUTO_SWITCH=0' "$STATE_FILE"
)

BATTERY_DIR="$TMP/nonexistent-battery" "$BAT" --help | grep -Fq 'usage:'

! grep -Eq 'temporary_full|timed MINUTES|cancel-timer|TEMPORARY_FULL' "$BAT"
! grep -Eq '(^|[[:space:]])sudo([[:space:]]|$)' "$BAT"
grep -Fq 'exec pkexec env' "$BAT"

printf 'PASS: BATTERY-CONTROL auto-switch tests\n'
