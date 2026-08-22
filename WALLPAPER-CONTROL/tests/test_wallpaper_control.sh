#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tool="$project_root/bin/caelestia-reapply-wallpaper-loop"
patch_file="$project_root/patches/caelestia-wallpaper-scroll-loop.patch"

temporary="$(mktemp -d)"
trap 'rm -rf -- "$temporary"' EXIT

stock="/etc/xdg/quickshell/caelestia"
local="$temporary/config/quickshell/caelestia"
archive="$temporary/archive"
test_home="$temporary/home"
shim="$test_home/.local/bin/caelestia-reapply-wallpaper-loop"

mkdir -p "$local" "$(dirname "$shim")"
printf 'original-local-tree\n' > "$local/original-sentinel.txt"
ln -s "$tool" "$shim"

run_tool() {
    HOME="$test_home" \
    CAELESTIA_STOCK_DIR="$stock" \
    CAELESTIA_LOCAL_DIR="$local" \
    YESKO_WALLPAPER_PATCH="$patch_file" \
    YESKO_ARCHIVE_ROOT="$archive" \
    YESKO_NO_RESTART=1 \
    "$tool" "$@"
}

check_output="$(run_tool --check)"
grep -q '^COMPATIBLE$' <<< "$check_output"

apply_output="$(run_tool --apply)"
grep -q '^PATCH APPLIED$' <<< "$apply_output"

patched_file="$local/modules/launcher/WallpaperList.qml"

[[ -f "$patched_file" ]]
[[ "$(grep -c 'YESKO_WALLPAPER_SCROLL_BEGIN' "$patched_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_WALLPAPER_SCROLL_END' "$patched_file")" -eq 1 ]]
[[ ! -e "$local/original-sentinel.txt" ]]

backup_count="$(
    find "$archive" \
        -mindepth 1 \
        -maxdepth 1 \
        -type d \
        -exec test -d '{}/caelestia' ';' \
        -print |
        wc -l
)"
[[ "$backup_count" -eq 1 ]]

status_output="$(run_tool --status)"
grep -q '^Command shim: PASS$' <<< "$status_output"
grep -q '^Local wallpaper patch: PASS$' <<< "$status_output"
grep -q '^Stock compatibility: PASS$' <<< "$status_output"
grep -q '^Runtime instance: SKIPPED$' <<< "$status_output"
grep -q '^STATUS: PASS$' <<< "$status_output"

backups_output="$(run_tool --show-backups)"
grep -q 'before-apply' <<< "$backups_output"

restore_output="$(run_tool --restore)"
grep -q '^RESTORED$' <<< "$restore_output"

[[ -f "$local/original-sentinel.txt" ]]
grep -q '^original-local-tree$' "$local/original-sentinel.txt"

post_restore_backups="$(
    find "$archive" \
        -mindepth 1 \
        -maxdepth 1 \
        -type d \
        -exec test -d '{}/caelestia' ';' \
        -print |
        wc -l
)"
[[ "$post_restore_backups" -eq 2 ]]

bash -n "$tool"
bash -n "$0"

printf 'PASS: Caelestia patches isolated check/apply/status/archive/restore test\n'
