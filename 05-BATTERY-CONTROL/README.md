# BATTERY-CONTROL

Canonical YCC source for Dell battery charge-limit control.

`bin/bat` exposes status and the supported charging policies used by the CLI and
Control Center backend. The optional `yesko-battery-auto-switch.timer` handles
the explicitly enabled 100% -> safe-limit transition; there is no separate
polling daemon.

Configuration and generated runtime state stay under this feature's `config/`
contract, while systemd unit source lives in `systemd/`. Privileged mutations
are reached through the YCC authentication boundary rather than shell strings
constructed by the GUI.

Run the focused regression with:

```bash
bash tests/test_auto_switch.sh
```
