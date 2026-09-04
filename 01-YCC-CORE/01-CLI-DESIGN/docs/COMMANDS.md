# Commands

```bash
yesko                         # terminal control center
thk --probe                   # hotkey configuration and session bridge
yesko-hypr-ipc probe          # read-only Hyprland IPC probe
yesko-hypr-ipc latency-probe  # bounded socket latency test
doc --agent-report            # compact AI-only System Doctor hand-off
dnsctl status                 # DNS policy status
bat status                    # battery policy status
```

Wallpaper compatibility and rollback:

```bash
caelestia-reapply-wallpaper-loop --status
caelestia-reapply-wallpaper-loop --check
caelestia-reapply-wallpaper-loop --apply
caelestia-reapply-wallpaper-loop --show-backups
caelestia-reapply-wallpaper-loop --restore
```

Normal hotkey, IPC and diagnostic commands are one-shot and leave no idle
process. Only explicitly enabled system services/timers remain resident.
