#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
script="$root/bin/cycle-power-profile"
grep -Fq 'powerprofilesctl get' "$script"
grep -Fq 'powerprofilesctl set "$next"' "$script"
grep -Fq 'performance) next="balanced"' "$script"
grep -Fq 'notify-send -a "YESKO Power"' "$script"
grep -Fq 'hl.bind("F9"' "$root/hypr/power-profile.lua"
printf 'PASS: F9 power-profile cycle uses the supported CLI and confirmation\n'
