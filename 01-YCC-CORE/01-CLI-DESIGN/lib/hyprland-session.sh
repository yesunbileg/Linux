#!/usr/bin/env bash
# Compatibility shim. Shared runtime ownership lives outside the Dashboard UI.

_yesko_dashboard_helper="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)/04-YESKO-RUNTIME/lib/hyprland-session.sh"
if [[ ! -r "$_yesko_dashboard_helper" ]]; then
  printf 'YESKO shared Hyprland session helper is missing: %s\n' \
    "$_yesko_dashboard_helper" >&2
  return 66 2>/dev/null || exit 66
fi
# shellcheck source=../../04-YESKO-RUNTIME/lib/hyprland-session.sh
source "$_yesko_dashboard_helper"
unset _yesko_dashboard_helper
