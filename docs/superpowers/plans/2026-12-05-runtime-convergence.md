# YCC runtime convergence implementation plan
**Goal:** Retire Browser Scripts and YCC thumbnail scope, converge verified GUI and gesture runtimes.
**Architecture:** Preserve canonical repository and existing user configuration. Stage changes separately, atomically replace generated components, validate runtime identity. No system packages, no new polling or services.
- [x] Red: test browser navigation, metadata API and source retirement. Green: remove the owned pages, card data and references. Keep Thunar Copy Location, external browser scripts and stock thumbnails untouched.
- [x] Red: prove old gesture binary and active-service restart gap. Green: embed source fingerprint, stage binary before install, restart and verify live executable, rollback binary and restart on failure.
- [x] Validate QML registry and backend, deploy through existing atomic overlay transaction; verify live shell IPC and exact file hashes.
- [x] Check DNS TLS and real resolver on demand; preserve unknown health when not measured.
- [x] Run focused and full regression tests; preserve original dirty hotkey work, no push.

## Verified results
- Core: 64/64 including installed overlay; installer: 6/6; hotkeys: 15/15; native IPC and DNS fixture passed.
- Live overlay drift: empty; live IPC reports six expected pages. Gesture source/build/live process match; DNS hostname-verified TLS and uncached query passed.
- Previous local dirty files preserved byte-for-byte. No package changes or push.
- Remaining limitations: stock Thunar optional thumbnail libraries are outside YCC; physical touchpad interaction not manually exercised; GUI reapply still requires explicit shell reload to refresh in-memory QML, and live IPC checks page identity rather than every loaded QML byte. Passive DNS status deliberately does not claim a fresh query without an explicit probe.
