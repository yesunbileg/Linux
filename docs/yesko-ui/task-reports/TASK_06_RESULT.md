# TASK 06 RESULT — Home Page: YESKO Core

## 1. Objective

Replace the old status-row Home page with a responsive visual system overview that communicates known system health, real warnings, active work, quick actions, and maintenance state within one glance.

## 2. Repository findings

The previous Home implementation was a text-heavy status/dashboard surface. It did not have a central system object, module-level visual routing, or a mechanism for a Home warning to focus the relevant destination control. The shared status-node component also lacked a visible tooltip, and the legacy integration tests still treated all QML timers as polling timers even though Task 04/05 introduced one-shot tooltip/result timers.

## 3. Files changed

- `qml/yesko/Backend.qml`
- `qml/yesko/components/ActionRow.qml`
- `qml/yesko/components/StatusNode.qml`
- `qml/yesko/pages/ModulePage.qml`
- `qml/yesko/pages/OverviewPage.qml`
- `tests/test_integration.py`
- `docs/yesko-ui/TASK_STATUS.md`

## 4. Files created

- `qml/yesko/visuals/CoreOrb.qml`
- `tests/test_task06_home_page.py`
- Task 06 evidence, report, and checkpoint files

## 5. Files intentionally unchanged

- Backend system command implementations and privilege allowlist.
- Page-specific final visual implementations for Input, Media, Power, Network, Maintenance, and Tools.
- Update/rollback/download execution logic.
- Original Caelestia palette/font sources.

## 6. Backend contracts used

- `snapshotData` and module-specific cached status.
- Structured active operation and owner page.
- Existing `runAction`, `requestConfirmation`, and safe navigation flows.
- New UI-only page/control focus request fields:
  - `requestedFocusPage`
  - `requestedFocusControl`
- Unknown/unfetched status is treated as neutral/loading, never healthy.

## 7. UI states implemented

- Responsive 7/5 Home grid with compact one-column fallback.
- 176/220/260 px central YESKO Core and 54/64/72 px module nodes.
- Six nodes at the specified orbit angles for Input, Media, Power, Network, Maintenance, and Tools.
- Healthy, loading, warning, error, and active visual states.
- Real battery-protection and DNS attention rules.
- `Needs attention` list with empty success state.
- Warning click navigates and requests focus for Safe 80%, DNS test, download URL, or the destination page's primary action.
- Active-task summary driven by reliable progress, stage, or step count.
- Four real quick actions: Safe 80%, Lock sudo, Show lyrics, New download.
- Last-backup and integration summary without raw paths.
- Reduced-motion support for the central core and status nodes.

## 8. Accessibility work

- Module nodes are focusable buttons with accessible name and state description.
- Enter/Return/Space activation and mouse/touch activation.
- Tooltip on hover and keyboard focus.
- Destination focus bridge for Home warnings and download navigation.
- Warning/error information is represented by text/icon/state, not color alone.

## 9. Tests run with exact commands

```bash
python -m unittest tests.test_task06_home_page -v
python -m unittest discover -s tests -v
python -m compileall -q src tests
git diff --check
```

A lexical brace/parenthesis/bracket balance check was also run for changed QML files because `qmllint` is not installed in this container.

## 10. Passed tests

- Task 06 focused tests: **8/8 passed**.
- Full suite: **59 tests passed with 3 environment-specific skips**.
- Python compileall passed.
- Git whitespace/diff check passed.
- Changed-QML lexical balance check passed.

The focused suite validates the 7/5 layout, exact object geometry, six-node angles, truthful unknown state, warning routing/focus, safe quick-action flows, reduced motion, accessible nodes, and removal of the old technical status-row Home UI.

## 11. Failed tests and exact reason

No failing tests remain. Three tests are explicitly skipped because this container does not contain:

1. the user's installed Caelestia overlay,
2. the user's `/mnt/work/.../bin/yesko` fallback path,
3. the `qmllint` executable.

The integration tests now distinguish those environment blockers from product failures and no longer reject one-shot UI timers as background polling.

## 12. Screenshots or render evidence

No live Quickshell screenshot is claimed because the user's Caelestia runtime and `qmllint` are unavailable in this container. Source-level geometry/state evidence and automated tests are stored in `docs/yesko-ui/evidence/`.

## 13. Remaining risks

- Live Canvas line rendering, Material icon availability, orbit placement, tooltip placement, and compact scroll behavior require validation in the user's real Caelestia environment.
- Destination focus currently bridges to the legacy ModulePage controls; later page tasks will replace those controls and preserve the same focus contract.
- The final screen-reader and theme audit remains Task 14.

## 14. Acceptance-criteria checklist

- [x] Home answers health, attention, active work, and navigation.
- [x] Responsive 7/5 preferred layout and compact stack.
- [x] Exact Core/node/orbit dimensions and six angles.
- [x] Healthy/warning/error/loading states are driven by known backend data.
- [x] Warning items navigate and focus the relevant destination control.
- [x] Four quick actions use existing safe backend flows.
- [x] No raw paths or removed technical status rows on Home.
- [x] Mouse, keyboard, tooltip, and accessible semantics implemented.
- [x] Reduced-motion behavior implemented.
- [x] Focused and full automated tests pass.
- [ ] Live Quickshell render validation — environment blocker documented.

## 15. Confidence percentage

**91% source-level confidence.** Remaining uncertainty is limited to live QML rendering, exact font/icon metrics, and runtime focus behavior in the user's installed Caelestia shell.
