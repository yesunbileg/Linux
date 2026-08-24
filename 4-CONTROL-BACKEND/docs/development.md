# Development and release checks

## Local validation

Run `make check` after every source change. The suite covers Python behavior,
native broker security, QML registry integrity, request lifecycle, update and
rollback behavior, and installed-overlay parity when a runtime is available.

For direct QML linting against an installed Caelestia tree:

```bash
qmllint -v -I ~/.config/quickshell/caelestia \
  qml/yesko/*.qml qml/yesko/components/*.qml qml/yesko/pages/*.qml
```

## Runtime verification

1. Create a safety snapshot.
2. Run reapply twice and confirm both succeed.
3. Reload Caelestia.
4. Open every registered page.
5. Exercise one successful action and one validation failure.
6. Confirm the UI is no longer busy after the failure.
7. Verify rollback only with a disposable snapshot fixture unless a real
   recovery is explicitly intended.

## Release content

Create archives from tracked files (`git archive`), never from the working
directory. Tracked custom data is included by design; caches, compiled brokers,
screenshots and test artifacts are not. A release must not be tagged while tests,
static QML validation, qmllint, reapply/idempotence, reload, or recovery checks
are failing.
