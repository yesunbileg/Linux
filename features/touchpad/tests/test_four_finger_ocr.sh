#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$root/scripts/build-four-finger-ocr"
"$root/bin/four-finger-ocr" --self-test
test "$("$root/bin/four-finger-ocr" --show-shortcut)" = "$("$root/bin/four-finger-tap-control" status)"

temporary="$(mktemp -d)"
trap 'rm -rf -- "$temporary"' EXIT
cc -O2 -std=c11 -Wall -Wextra -Werror "$root/tests/test_event_lifecycle.c" \
  -Wl,--wrap=open,--wrap=ioctl,--wrap=close,--wrap=poll,--wrap=write -o "$temporary/lifecycle"
"$temporary/lifecycle" poll
"$temporary/lifecycle" release
cp "$root/config/four-finger-ocr.conf" "$temporary/settings.conf"
YESKO_FOUR_FINGER_CONFIG="$temporary/settings.conf" \
  "$root/bin/four-finger-tap-control" set 'alt+t' >/dev/null
test "$(YESKO_FOUR_FINGER_CONFIG="$temporary/settings.conf" \
  "$root/bin/four-finger-tap-control" status)" = "ALT+T"
if YESKO_FOUR_FINGER_CONFIG="$temporary/settings.conf" \
  "$root/bin/four-finger-tap-control" set 'T' >/dev/null 2>&1; then
  printf 'FAIL: shortcut without a modifier was accepted\n' >&2
  exit 1
fi

grep -Fq 'ExecStart=%h/.local/bin/yesko-four-finger-ocr' \
  "$root/systemd/yesko-four-finger-ocr.service"
grep -Fq 'max_tap_ms=250' "$root/config/four-finger-ocr.conf"
grep -Fq 'movement_percent=4.0' "$root/config/four-finger-ocr.conf"
grep -q '^shortcut='  "$root/config/four-finger-ocr.conf"

printf 'PASS: configurable four-finger tap integration checks\n'
