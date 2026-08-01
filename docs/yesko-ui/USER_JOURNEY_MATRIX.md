# YESKO Control Center — Task 16 User Journey Matrix

## Evidence levels

- **Automated pass**: repository test exercises the contract or failure path.
- **Static pass**: source/import/layout/package evidence is valid without a live Qt runtime.
- **Live pending**: requires the user's Arch/Hyprland/Caelestia hardware and is not claimed as completed here.

| ID | Journey | Computer-independent evidence | Result here | Live-computer validation still required |
|---|---|---|---|---|
| J01 | View health and navigate from a Home warning | `test_task06_home_page` verifies six status nodes, real unknown/warning states, and warning target routing. | Automated pass | Confirm focus lands visibly on the correct live control. |
| J02 | Add, edit, and delete a snippet without seeing an ID | `test_task07_input_page` verifies visual key picker, hidden backend ID, duplicate prevention, editor and delete confirmation. | Automated pass | Perform real hotkey save/delete through installed `thk`. |
| J03 | Adjust pointer preset and calibrate | `test_task07_input_page` verifies three presets, exact Advanced controls, pending/calibration states and keyboard targets. | Automated pass | Confirm physical touchpad behavior and calibration process. |
| J04 | Configure download with all extras and preserve the form across pages | `test_task02_safety_state` and `test_task08_media_page` verify persistent pages, one URL validator, and all eight extras combinations. | Automated pass | Download real media and inspect files/progress. |
| J05 | Change Safe 80 → Full 100 → Auto, including failure revert | `test_task09_power_page` verifies exact fill, preview/confirm/pending/refresh/verify/revert and all three modes. | Automated pass | Verify thresholds and charging behavior on the real battery/controller. |
| J06 | Enable, test, disable, and roll back DNS | `test_task10_network_security` verifies normalized DNS state, context actions, confirmation/auth, and rollback route. | Automated pass | Run against real NetworkManager/resolver and confirm connectivity protection. |
| J07 | Change sudo policy and lock now | `test_task10_network_security` verifies policy markers, no fake remaining time, confirmation/auth and lock route. | Automated pass | Confirm actual sudo timestamp/cache behavior. |
| J08 | Run safe update through six truthful stages | `test_task02_safety_state`, `test_task11_maintenance`, and `test_update` verify stage events, safety snapshot, reapply, verification and failure rollback availability. | Automated pass | Run with the installed Caelestia updater and observe live QML stage rendering. |
| J09 | Select a backup and cancel rollback | `test_task11_maintenance` verifies complete-snapshot selection, preview, contextual final label, safe Cancel, and safety backup before restore. | Automated pass | Inspect real snapshot paths/permissions and cancel/restore in the live UI. |
| J10 | Run diagnostics and inspect a failure | `test_task02_safety_state` and `test_task11_maintenance` verify `ownerPage: maintenance`, honest Not checked state, failure details and global task routing. | Automated pass | Run real doctor checks and inspect machine-specific failures. |
| J11 | Open an available tool and handle an unavailable tool | `test_task12_tools` verifies four distinct launchers, installed/unavailable states and no misleading Open action. | Automated pass | Open installed Syncthing/Codex/Claude/Gemini processes. |
| J12 | Align frames using drag, keyboard, range, and FPS | `test_task12_tools` verifies safe PNG enumeration, 44×44 hit targets, drag/keyboard steps, valid range and FPS choices. | Automated pass | Exercise pointer dragging and real PNG output on the live Qt canvas. |
| J13 | Close during download/update through every close route | `test_task02_safety_state`, `test_task05_global_shell`, and `test_task14_motion_accessibility` verify one guarded `requestClose()`, safe Escape, safe default focus and close policy. | Automated pass | Verify compositor close, Super+Y, window X and IPC against live Quickshell. |
| J14 | Complete core tasks using keyboard only | Task 05/07/09/10/11/12/14 tests verify sidebar arrows, Enter/Space, Ctrl+K, Ctrl+R, modal focus trap/return and visual-control keyboard paths. | Automated/static pass | Full live focus-order and screen-reader exercise. |
| J15 | Repeat the interface with reduced motion | `test_task14_motion_accessibility` verifies explicit preference, static replacements, no bounce/elastic, and hidden-page animation pause contracts. | Automated pass | Confirm desktop preference discovery and every live animation. |

## Overall result

All fifteen journeys have computer-independent automated or static evidence. None is claimed as a complete hardware/runtime journey until the live-computer column is exercised on the user's actual installation.
