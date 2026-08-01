# TASK 15 RESULT — Backend Integration, Data Normalization, and Human Error Language

## 1. Objective

Create one truthful UI-facing backend envelope for all module status/action results, stop page components from independently guessing raw CLI text, preserve technical evidence behind a collapsed detail layer, and replace generic failures with action-specific language a non-developer can act on.

## 2. Repository findings

Status and action payloads had grown organically: some modules returned nested structured dictionaries, some returned top-level fields, and several QML pages still treated raw `output` as the primary user explanation. DNS and sudo normalization existed only locally, stream events used a different shape, and action failures commonly collapsed to one generic message. The backend also allowed an unbounded operation log to be appended into the UI process. Existing page mutation flows already used preview/confirmation/auth/pending/refresh patterns from Tasks 02–12, so this task normalized their data boundary rather than replacing those verified flows.

## 3. Files changed

- `src/yesko_control/core.py`
- `src/yesko_control/cli.py`
- `qml/yesko/Backend.qml`
- `qml/yesko/components/OutputCard.qml`
- `qml/yesko/pages/InputPage.qml`
- `qml/yesko/pages/MediaPage.qml`
- `qml/yesko/pages/PowerPage.qml`
- `qml/yesko/pages/NetworkSecurityPage.qml`
- `qml/yesko/pages/ModulePage.qml`
- `docs/yesko-ui/TASK_STATUS.md`

## 4. Files created

- `tests/test_task15_normalization_errors.py`
- Task 15 focused/full/static-check evidence logs
- This report
- Task 15 checkpoint archive

## 5. Files intentionally unchanged

- The seven-page layouts and 2.5D geometry were not redesigned in this task.
- Privilege, confirmation, rollback, close protection, and operation conflict rules remain as implemented and tested in earlier tasks.
- Raw technical output is preserved for troubleshooting; it is no longer the default user-facing explanation.
- No unsupported live-machine status field was invented. Unknown remains unknown.

## 6. Backend contracts used

Every normalized result now exposes:

```text
state
data
updatedAt
requestId
errorCode
humanSummary
technicalDetails
```

`normalize_ui_payload()` is idempotent and preserves compatibility fields. `status()`, `snapshot()`, actions, nested DNS/sudo payloads, CLI command results, task stream events, update stream events, and exceptions pass through the same normalization boundary. Status cache entries retain request IDs so stale-response protection remains intact.

Action-specific summaries cover battery, network/DNS, sudo, download, snippet, touchpad, media, update, diagnostics, backup/rollback, and tool operations. Successful system mutations continue to refresh/verify their affected module where the backend supports verification.

## 7. UI states implemented

- Page status/error surfaces prefer `humanSummary`.
- Raw output is exposed as `technicalDetails` only behind the detail view.
- Cache entries retain `updatedAt`, `errorCode`, normalized summary/detail, and request ID.
- Active operation streams consume normalized summary/detail without losing stage/progress data.
- UI operation logs are bounded to 2,000 lines and 256 KiB.
- Failure text explains what happened, what state was preserved or may remain, and the next action where known.
- Unknown/unverified state remains neutral rather than being converted to success.

## 8. Accessibility work

Human-readable summaries reduce dependence on terminal jargon. Error state remains available as text and semantic state rather than color/glow only. Technical details remain selectable and available without replacing the primary explanation.

## 9. Tests run with exact commands

```bash
python -m unittest tests.test_task15_normalization_errors -v
python -m unittest discover -s tests -v
python tools/validate_qml_source.py
python -m compileall -q src tests tools
git diff --check
```

## 10. Passed tests

- Task 15 focused tests: **7/7 passed**.
- Full suite: **154 tests passed, 3 environment-specific skips**.
- QML lexical validation: **65 files passed**.
- Python compileall passed.
- Git whitespace/diff validation passed.

## 11. Failed tests and exact reason

No tests failed. The same three integration checks remain skipped because this container does not contain the user's installed Caelestia overlay, terminal fallback installation, or `qmllint` executable.

## 12. Screenshots or render evidence

This task changed data contracts and error language, not geometry. No live Quickshell screenshot is claimed. Source contracts and automated payload/page tests are the available evidence in this environment.

## 13. Remaining risks

- Real command output variations on the user's machine may reveal additional action-specific error codes/messages that should be added after live testing.
- The normalization layer intentionally does not infer unsupported fields from ambiguous prose.
- Live Quickshell rendering and screen-reader announcement behavior remain real-computer validation items.
- The in-memory UI log is bounded; persistence beyond that uses only existing safe logging behavior and was not invented here.

## 14. Acceptance-criteria checklist

- [x] One explicit normalized status/action envelope.
- [x] Battery, network/DNS, sudo, media, downloads, hotkeys, touchpad, maintenance, backups, diagnostics, and tools use the same contract.
- [x] Repeated QML raw-text parsing removed from primary page error/status surfaces.
- [x] Preview/confirm/auth/pending/verify/revert flows preserved.
- [x] Action-specific, actionable human summaries.
- [x] Raw technical details retained but collapsed.
- [x] UI log bounded to 2,000 lines or 256 KiB.
- [x] No state/progress/success fabricated.
- [ ] Real-machine command-output variants — documented live validation item.

## 15. Confidence percentage

**94% code-level confidence.** Remaining uncertainty is limited to real-machine command/output variations and live Quickshell behavior unavailable in this container.
