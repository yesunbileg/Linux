#!/usr/bin/env bash
# Shared, on-demand Hyprland session bridge for YESKO one-shot helpers.

yesko_runtime_error_log() {
  local component="$1"
  shift
  local state_dir timestamp

  state_dir="${XDG_STATE_HOME:-$HOME/.local/state}/yesko"
  timestamp="$(date '+%Y-%m-%dT%H:%M:%S%z')"
  (
    umask 077
    mkdir -p "$state_dir"
    printf '%s [%s] %s\n' "$timestamp" "$component" "$*" >> "$state_dir/hotkey.log"
  ) 2>/dev/null || true
}

yesko_hyprland_valid_token() {
  [[ "$1" =~ ^[A-Za-z0-9_.-]+$ ]]
}

yesko_hyprland_socket_ready() {
  local signature="$1" socket_path
  socket_path="${YESKO_HYPRLAND_SOCKET:-$XDG_RUNTIME_DIR/hypr/$signature/.socket.sock}"
  [[ -S "$socket_path" ]]
}

yesko_read_hyprland_cache() {
  local cache_file line key value
  cache_file="${YESKO_HYPRLAND_ENV_FILE:-$XDG_RUNTIME_DIR/yesko/hyprland-session.env}"
  YESKO_CACHED_HYPRLAND_SIGNATURE=""
  YESKO_CACHED_WAYLAND_DISPLAY=""
  YESKO_CACHED_HYPRLAND_CONFIG_PROVIDER=""
  [[ -r "$cache_file" ]] || return 1

  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" == *=* ]] || continue
    key="${line%%=*}"
    value="${line#*=}"
    case "$key" in
      HYPRLAND_INSTANCE_SIGNATURE)
        YESKO_CACHED_HYPRLAND_SIGNATURE="$value"
        ;;
      WAYLAND_DISPLAY)
        YESKO_CACHED_WAYLAND_DISPLAY="$value"
        ;;
      YESKO_HYPRLAND_CONFIG_PROVIDER)
        YESKO_CACHED_HYPRLAND_CONFIG_PROVIDER="$value"
        ;;
    esac
  done < "$cache_file"

  yesko_hyprland_valid_token "$YESKO_CACHED_HYPRLAND_SIGNATURE" &&
    yesko_hyprland_valid_token "$YESKO_CACHED_WAYLAND_DISPLAY" &&
    [[ "$YESKO_CACHED_HYPRLAND_CONFIG_PROVIDER" == "lua" ||
       "$YESKO_CACHED_HYPRLAND_CONFIG_PROVIDER" == "plain" ]] &&
    yesko_hyprland_socket_ready "$YESKO_CACHED_HYPRLAND_SIGNATURE"
}

yesko_write_hyprland_cache() {
  local cache_file state_dir temporary
  cache_file="${YESKO_HYPRLAND_ENV_FILE:-$XDG_RUNTIME_DIR/yesko/hyprland-session.env}"
  state_dir="$(dirname "$cache_file")"
  (
    umask 077
    mkdir -p "$state_dir"
    chmod 700 "$state_dir"
    temporary="$(mktemp "$state_dir/.hyprland-session.env.XXXXXX")"
    trap 'rm -f -- "$temporary"' EXIT
    printf 'HYPRLAND_INSTANCE_SIGNATURE=%s\nWAYLAND_DISPLAY=%s\n' \
      "$HYPRLAND_INSTANCE_SIGNATURE" "$WAYLAND_DISPLAY" > "$temporary"
    if [[ "${YESKO_HYPRLAND_CONFIG_PROVIDER:-}" == "lua" ||
          "${YESKO_HYPRLAND_CONFIG_PROVIDER:-}" == "plain" ]]; then
      printf 'YESKO_HYPRLAND_CONFIG_PROVIDER=%s\n' \
        "$YESKO_HYPRLAND_CONFIG_PROVIDER" >> "$temporary"
    fi
    chmod 600 "$temporary"
    mv -f -- "$temporary" "$cache_file"
    trap - EXIT
  )
}

yesko_load_hyprland_environment() {
  local component="${1:-yesko}"
  local instances signature display
  local -a hyprland_pids

  if [[ -z "${XDG_RUNTIME_DIR:-}" ]]; then
    export XDG_RUNTIME_DIR="/run/user/${UID}"
  fi
  if yesko_hyprland_valid_token "${HYPRLAND_INSTANCE_SIGNATURE:-}" &&
    yesko_hyprland_valid_token "${WAYLAND_DISPLAY:-}" &&
    yesko_hyprland_socket_ready "$HYPRLAND_INSTANCE_SIGNATURE"; then
    if [[ "${YESKO_HYPRLAND_CONFIG_PROVIDER:-}" != "lua" &&
          "${YESKO_HYPRLAND_CONFIG_PROVIDER:-}" != "plain" ]] &&
      yesko_read_hyprland_cache &&
      [[ "$YESKO_CACHED_HYPRLAND_SIGNATURE" == "$HYPRLAND_INSTANCE_SIGNATURE" ]]; then
      export YESKO_HYPRLAND_CONFIG_PROVIDER="$YESKO_CACHED_HYPRLAND_CONFIG_PROVIDER"
    fi
    return 0
  fi

  if yesko_read_hyprland_cache; then
    export HYPRLAND_INSTANCE_SIGNATURE="$YESKO_CACHED_HYPRLAND_SIGNATURE"
    export WAYLAND_DISPLAY="$YESKO_CACHED_WAYLAND_DISPLAY"
    export YESKO_HYPRLAND_CONFIG_PROVIDER="$YESKO_CACHED_HYPRLAND_CONFIG_PROVIDER"
    return 0
  fi

  mapfile -t hyprland_pids < <(pgrep -u "$UID" -x Hyprland 2>/dev/null || true)
  if (( ${#hyprland_pids[@]} != 1 )); then
    printf '%s: expected exactly one active Hyprland session, found %s.\n' \
      "$component" "${#hyprland_pids[@]}" >&2
    return 1
  fi

  instances="$(hyprctl instances -j 2>/dev/null || true)"
  signature="$(jq -r --argjson pid "${hyprland_pids[0]}" \
    '.[] | select(.pid == $pid) | .instance' <<< "$instances")"
  display="$(jq -r --argjson pid "${hyprland_pids[0]}" \
    '.[] | select(.pid == $pid) | .wl_socket' <<< "$instances")"
  if [[ -z "$signature" || "$signature" == "null" || -z "$display" || "$display" == "null" ]]; then
    printf '%s: current Hyprland instance was not found.\n' "$component" >&2
    return 1
  fi

  export HYPRLAND_INSTANCE_SIGNATURE="$signature"
  export WAYLAND_DISPLAY="$display"
  yesko_write_hyprland_cache || true
}

yesko_hyprland_probe() {
  local component="${1:-yesko}" active_window window_class

  yesko_load_hyprland_environment "$component" || return 1
  active_window="$(hyprctl activewindow -j 2>/dev/null)" || {
    printf '%s: could not inspect the active window.\n' "$component" >&2
    return 1
  }
  window_class="$(jq -r '.class // .initialClass // empty' <<< "$active_window")"
  if [[ -z "$window_class" || "$window_class" == "null" ]]; then
    printf '%s: active window class is unavailable.\n' "$component" >&2
    return 1
  fi
  printf 'PASS: Hyprland session bridge ready · active class: %s\n' "$window_class"
}
