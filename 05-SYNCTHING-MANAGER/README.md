# SYNCTHING-MANAGER

`syn` is the friendly terminal UI for the local Syncthing service.

It is keyboard-first and safe by default:

- shows the service, folders, devices, and current error queue;
- adds, edits, pauses, resumes, shares, unshares, scans, and removes folders;
- adds, renames, pauses, resumes, manages addresses for, and removes devices;
- edits folder ignore patterns and basic file-versioning mode;
- starts, stops, and restarts the user service;
- shows pending offers, current errors, and recent service logs;
- requires confirmation for every state-changing action, with typed confirmation
  for removal and override actions;
- does not offer a direct file delete command;
- opens the official Web GUI at `http://127.0.0.1:8384` when requested.

The manager uses `syncthing cli` for live data and falls back to the local
Syncthing config while the service is stopped. It reuses the shared YESKO
branding and pet poses from the `01-YCC-CORE/01-CLI-DESIGN` presentation layer.

Run `syn`, or use `syn status` for a compact non-interactive check. Syncthing's
dangerous override is only offered for send-only and receive-only folders, with
a typed confirmation because it can replace or delete synchronized data.
