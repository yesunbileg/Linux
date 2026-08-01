# TASK 11 RESULT — Maintenance: Update Stack, Backups, Rollback, Diagnostics

## 1. Objective

Replace the Maintenance text/action list with a truthful six-stage update stack, complete-snapshot cards, protected selected-snapshot rollback, explicit diagnostics nodes, and human-readable failure/recovery feedback.

## 2. Repository findings

The update runner already emitted six real stages, but the old page reconstructed progress from one numeric index and could not preserve individual stage terminal states. Rollback confirmation incorrectly routed `updates/rollback` through the generic action CLI, which does not support that action. Status exposed only one backup path and did not prove snapshot completeness. Rollback also validated archived files while restoring, which could allow a partial restore before discovering a missing archive. The doctor output had no normalized seven-module result and therefore could not safely drive a visual grid.

## 3. Files changed

- `qml/yesko/Backend.qml`
- `qml/yesko/pages/UpdatesPage.qml`
- `qml/yesko/assets/asset-metadata.json`
- `src/yesko_control/core.py`
- `src/yesko_control/update.py`
- `docs/yesko-ui/TASK_STATUS.md`

## 4. Files created

- `qml/yesko/visuals/MaintenanceStack.qml`
- Nine layered Maintenance SVG assets under `qml/yesko/assets/svg/maintenance/`
- `tests/test_task11_maintenance.py`
- Task 11 evidence, report, and checkpoint files

## 5. Files intentionally unchanged

- The real Caelestia update command and six-stage order.
- Privileged update authentication broker.
- Existing preflight, reapply, and integration verification logic.
- Global seven-page navigation.
- Raw technical logs, which remain collapsed by default.

## 6. Backend contracts used

Update stages:

- `authentication`
- `snapshot`
- `preflight`
- `update`
- `reapply`
- `verify`

The operation model now retains per-stage state, detail, snapshot path, and rollback availability in active state and history.

Snapshot status now exposes up to three cards with:

- `id`
- `path`
- `created_at`
- `complete`
- `size_bytes`
- `size_reliable`
- `affected_paths`
- `missing_archives`

Specific rollback uses `yesko-control update rollback --snapshot <path>`. The selected path must be inside the configured snapshot root. The complete source snapshot is fully preflighted before any target changes. A new current-state safety snapshot is created before restore.

Diagnostics explicitly normalize only reported module/status lines into Input, Media, Power, Network, Maintenance, Tools, and Core. Unreported modules remain `not_checked`.

## 7. UI states implemented

- Responsive 7/5 Maintenance layout with compact stacking.
- 500/620/720 × 410/500/580 hero sizing.
- Six reusable 380×64 visual plates with 18–22 px overlap and 5/16 px perspective offsets.
- Waiting, running, success, warning, error, and cancelled states preserved per stage.
- `Step N of 6`; no fabricated whole-update percentage.
- Primary `Update Caelestia safely` flow with contextual confirmation and authentication.
- Up to three 320–360×76-style backup cards showing date, completeness, and size only when recorded reliably.
- Incomplete snapshots cannot be selected or restored.
- Selected backup preview and final named restore confirmation.
- Current-state safety backup before rollback.
- Seven 52×52 diagnostic nodes with Pass, Warning, Fail, Not checked, and indeterminate scanning states.
- Update failure explains the stopped stage, previous-state safety, and snapshot availability.
- Compatibility, reapply, versions, paths, and technical output remain inside Advanced/details UI.

## 8. Accessibility work

- Backup cards are keyboard-accessible radio controls with explicit names, descriptions, checked state, Enter/Space activation, and visible focus.
- Update, restore, diagnostics, retry, and advanced controls use shared accessible buttons.
- Diagnostic nodes retain labels/tooltips and do not rely on color or animation alone.
- Stage layers expose stage name and state to assistive technology.
- Repeating stage motion pauses with reduced motion and hidden-page state.
- Destructive rollback is never default-focused and Escape cancels through the shared confirmation system.

## 9. Tests run with exact commands

```bash
python -m unittest tests.test_task11_maintenance -v
python -m unittest discover -s tests -v
python -m compileall -q src tests
git diff --check
```

Changed QML files passed lexical delimiter checks. All nine Maintenance SVG files passed XML and `viewBox` validation. `qmllint` remains unavailable in this container.

## 10. Passed tests

- Task 11 focused tests: **12/12 passed**.
- Full suite: **117 tests passed with 3 environment-specific skips**.
- Stage-state persistence, exact layout, assets, snapshot completeness, reliable size metadata, older complete backup discovery, selected rollback routing, preflight, automatic safety snapshot, diagnostics normalization, owner-page routing, accessibility, errors, and technical-detail behavior passed.
- Python compileall, Git diff validation, QML lexical validation, and SVG validation passed.

## 11. Failed tests and exact reason

No tests failed. Three existing integration checks remain skipped because the container lacks the user’s installed Caelestia overlay, terminal fallback path, and `qmllint`.

## 12. Screenshots or render evidence

No live Quickshell rendering is claimed. Source geometry, backend workflow, unit tests, lexical checks, and SVG evidence are stored under `docs/yesko-ui/evidence/`.

## 13. Remaining risks

- Live plate perspective, text metrics, SVG compositing, modal focus return, and actual Caelestia update output require the real Arch/Caelestia environment.
- Diagnostics nodes remain `Not checked` unless the doctor output uses explicit module/status labels; this is intentional truthfulness.
- Snapshot size is shown only for snapshots created with the new metadata.
- Task 13 and Task 14 will perform cross-page asset and motion/accessibility QA.

## 14. Acceptance-criteria checklist

- [x] Real six-stage visual stack.
- [x] Waiting/running/success/warning/error/cancelled states.
- [x] Stage event truthfulness and no fake whole-update percentage.
- [x] Safe update confirmation and authentication.
- [x] Up to three complete/incomplete backup cards.
- [x] Full paths hidden by default.
- [x] Selected backup preview; no one-click rollback.
- [x] Specific snapshot passed through the correct update route.
- [x] Complete snapshot preflight before changes.
- [x] Current-state safety snapshot before restore.
- [x] Seven diagnostics nodes without fake per-module completion.
- [x] Diagnostics remain under Maintenance owner page and task history.
- [x] Human error/recovery text and collapsed technical details.
- [x] Focused and full regression tests pass.
- [ ] Live Quickshell visual/input validation — environment blocker documented.

## 15. Confidence percentage

**94% source/backend confidence.** Remaining uncertainty is live Quickshell rendering and the user’s real doctor/update command output.
