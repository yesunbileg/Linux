#!/usr/bin/env bash
set -euo pipefail

project_root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)"
tool="$project_root/bin/caelestia-reapply-wallpaper-loop"
controller_source="$project_root/bin/caelestia-live-wallpaper"
patch_file="$project_root/patches/caelestia-wallpaper-scroll-loop.patch"

temporary="$(mktemp -d)"
trap 'rm -rf -- "$temporary"' EXIT

stock="/etc/xdg/quickshell/caelestia"
local="$temporary/config/quickshell/caelestia"
archive="$temporary/archive"
test_home="$temporary/home"
shim="$test_home/.local/bin/caelestia-reapply-wallpaper-loop"
live_controller="$temporary/bin/caelestia-live-wallpaper"

mkdir -p "$local" "$(dirname -- "$shim")"
printf 'original-local-tree\n' > "$local/original-sentinel.txt"
ln -s "$tool" "$shim"

run_tool() {
    HOME="$test_home" \
    CAELESTIA_STOCK_DIR="$stock" \
    CAELESTIA_LOCAL_DIR="$local" \
    YESKO_WALLPAPER_PATCH="$patch_file" \
    YESKO_LIVE_WALLPAPER_TARGET="$live_controller" \
    YESKO_ARCHIVE_ROOT="$archive" \
    YESKO_NO_RESTART=1 \
    "$tool" "$@"
}

check_output="$(run_tool --check)"
grep -q '^COMPATIBLE$' <<< "$check_output"
grep -q '^Live controller source: ' <<< "$check_output"

apply_output="$(run_tool --apply)"
grep -q '^PATCH APPLIED$' <<< "$apply_output"

patched_file="$local/modules/launcher/WallpaperList.qml"
service_file="$local/services/Wallpapers.qml"
background_file="$local/modules/background/Wallpaper.qml"
ycc_overlay="$local/modules/yesko/YeskoIntegration.qml"
shell_file="$local/shell.qml"

[[ -f "$patched_file" ]]
[[ -f "$ycc_overlay" ]]
[[ "$(grep -c 'YESKO_CONTROL_CENTER_IMPORT_BEGIN' "$shell_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_CONTROL_CENTER_BEGIN' "$shell_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_WALLPAPER_SCROLL_BEGIN' "$patched_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_WALLPAPER_SCROLL_END' "$patched_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_LIVE_WALLPAPER_BEGIN' "$service_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_LIVE_WALLPAPER_END' "$service_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_LIVE_PREVIEW_BEGIN' "$background_file")" -eq 1 ]]
[[ "$(grep -c 'YESKO_LIVE_PREVIEW_END' "$background_file")" -eq 1 ]]
grep -Fq 'Wallpapers.queryLauncher(search)' "$patched_file"
grep -Fq 'function previewCurrentIndex(): void {' "$patched_file"
grep -Fq 'const entry = scriptModel.values[currentIndex]' "$patched_file"
grep -Fq 'function setLiveWallpaper(path: string): void {' "$service_file"
grep -Fq 'function refreshLauncherList(): void {' "$service_file"
grep -Fq 'onEntriesChanged: root.refreshLauncherList()' "$service_file"
grep -Fq 'path: Paths.wallsdir' "$service_file"
grep -Fq 'const images = [...wallpapers.entries].filter' "$service_file"
grep -Fq 'property string visualCurrent' "$service_file"
grep -Fq 'liveCurrent || actualCurrent' "$service_file"
grep -Fq 'property string source: Wallpapers.visualCurrent' "$background_file"
grep -Fq 'id: videoComp' "$background_file"
! grep -Fq 'id: staticLayer' "$background_file"
[[ -L "$live_controller" ]]
[[ "$(readlink -f -- "$live_controller")" == "$(readlink -f -- "$controller_source")" ]]
! grep -Fq 'mpvpaper' "$controller_source"
[[ ! -e "$local/original-sentinel.txt" ]]

backup_count="$(find "$archive" -mindepth 1 -maxdepth 1 -type d -exec test -f '{}/payload.tar.gz' ';' -print | wc -l)"
[[ "$backup_count" -eq 1 ]]
backup_dir="$(find "$archive" -mindepth 1 -maxdepth 1 -type d -exec test -f '{}/payload.tar.gz' ';' -print | head -n1)"
[[ -n "$backup_dir" ]]
[[ -f "$backup_dir/metadata.txt" ]]
[[ ! -e "$backup_dir/caelestia" ]]
[[ ! -L "$backup_dir/live-wallpaper-controller" ]]
[[ "$(find "$backup_dir" -type l | wc -l)" -eq 0 ]]
grep -q '^storage=inert-tar-gzip-v1$' "$backup_dir/metadata.txt"
tar -tzf "$backup_dir/payload.tar.gz" | grep -q 'caelestia'

status_output="$(run_tool --status)"
grep -q '^Command shim: PASS$' <<< "$status_output"
grep -q '^Local wallpaper patch: PASS$' <<< "$status_output"
grep -q '^Live wallpaper controller: PASS$' <<< "$status_output"
grep -q '^Stock compatibility: PASS$' <<< "$status_output"
grep -q '^Runtime instance: SKIPPED$' <<< "$status_output"
grep -q '^STATUS: PASS$' <<< "$status_output"

backups_output="$(run_tool --show-backups)"
grep -q 'before-apply' <<< "$backups_output"

restore_output="$(run_tool --restore)"
grep -q '^RESTORED$' <<< "$restore_output"
[[ -f "$local/original-sentinel.txt" ]]
grep -q '^original-local-tree$' "$local/original-sentinel.txt"

post_restore_backups="$(find "$archive" -mindepth 1 -maxdepth 1 -type d -exec test -f '{}/payload.tar.gz' ';' -print | wc -l)"
[[ "$post_restore_backups" -eq 2 ]]

bash -n "$tool"
bash -n "$controller_source"
bash -n "$0"

printf 'PASS: Caelestia live wallpaper patch/check/apply/status/archive/restore test\n'
