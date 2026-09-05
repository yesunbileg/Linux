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
mkdir -p "$BATTERY_DIR"
mkdir -p "$STATE_DIR"
printf '95\n' > "$BATTERY_DIR/charge_control_start_threshold"
printf '100\n' > "$BATTERY_DIR/charge_control_end_threshold"
printf '100\n' > "$BATTERY_DIR/capacity"
printf 'Charging\n' > "$BATTERY_DIR/status"

cat > "$STATE_FILE" <<'EOF'
SAFE_START=75
SAFE_END=80
AUTO_SWITCH=0
EOF
manual_no_change="$(YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE" YESKO_BATTERY_AUTO_SWITCH_TEST=1 "$HELPER")"
[[ -z "$manual_no_change" ]]
[[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" == 95 ]]
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 100 ]]

sed -i 's/^AUTO_SWITCH=0$/AUTO_SWITCH=1/' "$STATE_FILE"
output="$(YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE" YESKO_BATTERY_AUTO_SWITCH_TEST=1 "$HELPER")"
[[ "$output" == 'SWITCHED: 100% reached -> 75%/80% protection' ]]
[[ "$(<"$BATTERY_DIR/charge_control_start_threshold")" == 75 ]]
[[ "$(<"$BATTERY_DIR/charge_control_end_threshold")" == 80 ]]

no_change="$(YESKO_BATTERY_DIR="$BATTERY_DIR" YESKO_BATTERY_STATE_FILE="$STATE_FILE" YESKO_BATTERY_AUTO_SWITCH_TEST=1 "$HELPER")"
[[ -z "$no_change" ]]

printf '100\n' > "$BATTERY_DIR/charge_control_end_threshold"
sed -i 's/^AUTO_SWITCH=1$/AUTO_SWITCH=0/' "$STATE_FILE"
status="$(BATTERY_DIR="$BATTERY_DIR" BATTERY_STATE_DIR="$STATE_DIR" "$BAT" status)"
grep -Fqx 'auto switch: off (manual 100% mode)' <<<"$status"
sed -i 's/^AUTO_SWITCH=0$/AUTO_SWITCH=1/' "$STATE_FILE"
status="$(BATTERY_DIR="$BATTERY_DIR" BATTERY_STATE_DIR="$STATE_DIR" "$BAT" status)"
grep -Fqx 'auto switch: armed (at 100%: notify, then set 75%/80%)' <<<"$status"

! grep -Eq 'temporary_full|timed MINUTES|cancel-timer|TEMPORARY_FULL' "$BAT"

printf 'PASS: BATTERY-CONTROL auto-switch tests\n'
