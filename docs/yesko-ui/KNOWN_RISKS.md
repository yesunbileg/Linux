# YESKO Control Center — Known Risk Register after Task 16

## Known P0 defects

**None known in the computer-independent test scope.** This does not prove that no live-runtime P0 defect exists.

## Known P1 defects

**None confirmed in the computer-independent test scope.** The following are unverified live dependencies, not silently treated as passes:

1. Exact Quickshell/QML import, focus, layout, font, blur, and animation behavior.
2. Real Caelestia palette and display-scaling contrast/clipping.
3. Battery, DNS, sudo, touchpad, hotkey, lyrics, downloader, updater, rollback, doctor, and launcher commands on the user's machine.
4. Compositor/window-manager close paths in the live shell.

## Known P2 / release-cleanup items

1. Static reachability reports legacy/unused candidates that require Task 17 proof before removal.
2. Current README language predates the final task/background behavior and must be updated in Task 17.
3. `qmllint` is unavailable in this container; lexical/import validation is not a semantic replacement.
4. Static layout-contract PNGs are not live screenshots and cannot prove exact clipping or contrast.

## Environment blockers

- No `quickshell`, `qml`, or `qmlscene` executable.
- No `qmllint` executable.
- No installed user Caelestia overlay or `/mnt/work` tool suite.
- No access to the user's laptop battery, touchpad, network resolver, sudo cache, Hyprland session, or real content folders.

## Safety position

No environment blocker is converted into a claimed pass. Task 17 must package the product with a live-validation checklist and retain these blockers in the final report.
