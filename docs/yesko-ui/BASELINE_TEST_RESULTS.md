# YESKO Control Center — Baseline Test Results

## Environment

- Audit container user/home: `/home/oai`
- Project commit: `a086f23`
- Python: `/opt/pyvenv/bin/python`
- C compiler: `/usr/bin/cc`
- `qmllint`: not installed / not on PATH
- Caelestia installed overlay expected by tests: `/home/oai/.config/quickshell/caelestia/modules/yesko`
- User terminal fallback expected by integration test: `/mnt/work/PROJECTS/TERMINAL-DASHBOARD/DASHBOARD/bin/yesko`

This container is not the user's Arch/Caelestia installation, so machine-integration tests are expected to fail when they assert user-specific paths.

## Commands and outcomes

| Command | Exit | Outcome |
|---|---:|---|
| `python -m unittest discover -s tests -v` | 1 | 22 run: 19 passed, 2 failed, 1 errored |
| `python -m compileall -q src tests` | 0 | Python source/tests compile successfully |
| `cc -std=c11 -D_POSIX_C_SOURCE=200809L -Wall -Wextra -Werror -fsyntax-only libexec/yesko-auth-broker.c` | 0 | Native broker source passes strict syntax/warning check |
| `python -m json.tool manifest.json` | 0 | Manifest is valid JSON |
| `./bin/yesko-control --help` | 0 | CLI entry point imports and parser loads |
| `command -v qmllint` | 1 | QML lint tool unavailable in this container |

## Unit-test breakdown

### Passed — 19

Backend/security/task contracts:

1. Broker empty password cancels without sudo.
2. Broker rejects arbitrary commands before password read.
3. Every status command returns structured JSON.
4. Invalid task is rejected without shell execution.
5. Native broker contains only fixed command routes.
6. Password is forwarded only on stdin.
7. Privileged action rejects missing auth channel.
8. Snapshot is one-shot JSON.
9. Task cancellation terminates transient process group.
10. Task error state is structured.
11. Task loading/progress/success stream works.
12. Timeout and log redaction work.

Repository/QML static contracts:

13. Password UI is masked and cleared; no argv/environment password use.
14. Navigation has seven pages and current safety strings/components.
15. Window lifecycle has one owner and no polling timer.

Update workflow:

16. Incompatibility stops before package update.
17. Partial update failure offers rollback and restoration succeeds.
18. Reapply is idempotent and markers do not duplicate.
19. Successful fake update snapshots, reapplies and verifies.

### Failed due to non-user environment — 2

1. `test_installed_overlay_matches_project_source`
   - Expected an installed overlay in `/home/oai/.config/quickshell/caelestia/modules/yesko`.
   - The directory is absent in this container, so the target QML list is empty.
   - This does not show a source-code mismatch; it shows the user's installed overlay is unavailable here.

2. `test_terminal_yesko_fallback_is_unchanged`
   - Expected `~/.local/bin/yesko` to resolve to `/mnt/work/PROJECTS/TERMINAL-DASHBOARD/DASHBOARD/bin/yesko`.
   - In this container it resolves to `/home/oai/.local/bin/yesko`.
   - This is user-machine integration state, not repository logic.

### Error due to missing tool — 1

1. `test_qml_lints`
   - `qmllint` is not installed/on PATH.
   - The test raises `FileNotFoundError` before linting any file.

## Evidence files

- `docs/yesko-ui/evidence/task01-unittest.log`
- `docs/yesko-ui/evidence/task01-unittest.exit`
- `docs/yesko-ui/evidence/task01-compileall.log`
- `docs/yesko-ui/evidence/task01-broker-syntax.log`
- `docs/yesko-ui/evidence/task01-manifest-json.log`
- `docs/yesko-ui/evidence/task01-cli-help.log`
- `docs/yesko-ui/evidence/task01-qmllint-path.log`

## Baseline conclusion

The portable backend/security/update suite is healthy. Live installed-overlay equality, terminal fallback integrity, QML lint, visual rendering and actual Caelestia runtime behavior remain environment-dependent and must be rerun on the user's Arch Linux installation.
