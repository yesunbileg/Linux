#!/usr/bin/env bash
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
"$root/scripts/build-four-finger-ocr"
"$root/bin/four-finger-ocr" --self-test

grep -Fq 'ExecStart=%h/.local/bin/yesko-four-finger-ocr' \
  "$root/systemd/yesko-four-finger-ocr.service"
grep -Fq 'max_tap_ms=250' "$root/config/four-finger-ocr.conf"
grep -Fq 'movement_percent=4.0' "$root/config/four-finger-ocr.conf"

printf 'PASS: four-finger OCR integration checks\n'
