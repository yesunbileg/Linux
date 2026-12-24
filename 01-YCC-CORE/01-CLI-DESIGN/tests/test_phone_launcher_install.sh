#!/usr/bin/env bash
set -euo pipefail

cli_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
repo_root="$(cd "$cli_root/../.." && pwd -P)"
phone_bin="$repo_root/09-TERMINAL-HOTKEYS/bin"
test_home="$(mktemp -d)"
trap 'rm -rf -- "$test_home"' EXIT
bin="$test_home/.local/bin"
mkdir -p "$bin"

ln -s "$phone_bin/phone1" "$bin/phone1"
ln -s "$(realpath -m --relative-to="$bin" "$phone_bin/phone2")" "$bin/phone2"
printf 'local launcher\n' >"$bin/phone3"
ln -s "$test_home/other-phone" "$bin/phone4"
ln -s "$phone_bin/phone5" "$bin/phone5"
ln -s "$phone_bin/phone6" "$bin/phone6"
printf 'local phone command\n' >"$bin/phone"

if HOME="$test_home" "$cli_root/scripts/install.sh" --phone-only 2>/dev/null; then
  printf 'Expected installer to preserve the local phone command\n' >&2
  exit 1
fi
[[ "$(<"$bin/phone")" == 'local phone command' && -L "$bin/phone1" ]]
rm -- "$bin/phone"

ln -s "$test_home/other-phone" "$bin/phone"
if HOME="$test_home" "$cli_root/scripts/install.sh" --phone-only 2>/dev/null; then
  printf 'Expected installer to preserve the unrelated phone symlink\n' >&2
  exit 1
fi
[[ "$(readlink "$bin/phone")" == "$test_home/other-phone" && -L "$bin/phone1" ]]
rm -- "$bin/phone"

for attempt in 1 2; do
  HOME="$test_home" "$cli_root/scripts/install.sh" --phone-only
  [[ "$(readlink "$bin/phone")" == "$phone_bin/phone" ]]
  for mode in 1 2 5 6; do
    [[ ! -e "$bin/phone$mode" && ! -L "$bin/phone$mode" ]]
  done
  [[ "$(<"$bin/phone3")" == 'local launcher' ]]
  [[ "$(readlink "$bin/phone4")" == "$test_home/other-phone" ]]
  [[ ! -e "$bin/yesko" ]]
done

printf 'PASS: Phone launcher migration\n'
