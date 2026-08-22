# YESKO-RUNTIME

Shared, UI-independent runtime helpers used by more than one YESKO project.

`lib/hyprland-session.sh` resolves the active Hyprland/Wayland environment on
demand. A session-start hook writes the socket identity and config-provider type
to an atomic cache under `$XDG_RUNTIME_DIR`; hotkeys therefore do not run the
heavy `systeminfo` query per press. The resolver falls back to live discovery
only when that cache is missing or stale.

`yesko-hypr-ipc` and `src/hyprland_ipc.c` send bounded requests directly to
Hyprland's Unix socket. Hotkeys use the small one-shot command; the resident
touchpad reader links the same client and creates no child process per gesture.

The project does not run a daemon, poll in the background, or keep an extra
idle process alive.
