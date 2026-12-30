#!/usr/bin/env bash

set -euo pipefail

target="${1:-}"
if [[ ! "$target" =~ ^([1-9]|10)$ ]]; then
    exit 2
fi

special="$(hyprctl -j monitors | jq -r 'first(.[] | select(.focused == true)).specialWorkspace.name // ""')"

if [[ -n "$special" ]]; then
    special="${special#special:}"
    hyprctl --batch "dispatch togglespecialworkspace $special ; dispatch workspace $target" >/dev/null
else
    hyprctl dispatch workspace "$target" >/dev/null
fi
