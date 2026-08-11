# Security policy

## Privileged boundary

YESKO does not execute arbitrary shell strings. The native authentication
broker accepts a fixed module/action allowlist, passes arguments as an `execv`
array, reads the password only from stdin, wipes its password buffer, and
invalidates the sudo ticket after ordinary privileged actions.

The broker is compiled during reapply with the resolved battery and DNS tool
paths and installed mode `0700` under `~/.local/libexec/yesko-control/`.
Changing either privileged dependency changes the trusted root-executed code
boundary and requires a security review.

## Local data

The `data/` directory is user-owned runtime data and is excluded from Git and
release archives. Reapply restricts the directory to mode `0700` and existing
JSON files to `0600`. Do not add credentials or authentication tokens to QML
preferences, the manifest, command arguments, logs, or repository files.

## Reporting

Report security problems privately to the repository owner. Include the
affected commit, the action route, and a minimal reproduction without real
passwords, tokens, or private user data.
