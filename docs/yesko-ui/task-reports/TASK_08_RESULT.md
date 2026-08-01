# TASK 08 RESULT — Media Page: Lyrics and Download

## 1. Objective

Build a dedicated visual Media page with a real floating-lyrics layout preview/editor and a structured downloader whose validation, options, progress, and errors reflect actual backend behavior.

## 2. Repository findings

The backend exposed lyrics geometry but could only reset it, so a drag/resize editor would have been decorative without a validated geometry mutation. The downloader already supported video, playlist, M4A, MP3, and all eight extras combinations. Numeric progress is only trustworthy when the backend marks it reliable.

## 3. Files changed

- `qml/yesko/PageCompRegistry.qml`
- `src/yesko_control/core.py`
- `docs/yesko-ui/TASK_STATUS.md`

## 4. Files created

- `qml/yesko/pages/MediaPage.qml`
- `qml/yesko/visuals/LyricsPreview.qml`
- `qml/yesko/visuals/DownloadVisual.qml`
- `tests/test_task08_media_page.py`
- Task 08 evidence, report, and checkpoint files

## 5. Files intentionally unchanged

- Downloader command-line contract and safe task process-group handling.
- Floating lyrics state-file location and existing show/hide/background/reset/library actions.
- Global task drawer cancellation and close policy.
- Other page implementations.

## 6. Backend contracts used

- Media status: `floating_visible`, `transparent_background`, `geometry`, `library_available`.
- Downloads status and task action.
- New validated non-privileged `media/geometry_set` action for integer x/y/width/height.
- Download modes: `video-best`, `video-1080`, `video-720`, `video-480`, `audio-m4a`, `audio-mp3`, `playlist`.
- Canonical shared URL validator and comma-separated extras set.

## 7. UI states implemented

- Responsive 5/7 lyrics/downloader layout with compact stacking.
- 320/400/470 × 250/300/340 lyrics stage and clamped 230–330 × 82–110 lyrics card.
- Real visible/hidden, transparent/solid, x/y/width/height state.
- Edit mode with four resize handles, drag repositioning, 8 px guides, Apply/Cancel, default ghost preview, conditional dirty confirmation, and working Undo through geometry_set.
- Preserved Open library action.
- Structured URL area, Paste action, type tiles, supported quality/format selectors, all extras, folder picker, and 176×48 primary action.
- 220×124 media preview with 13 px progress ring and 12 px surrounding gap.
- Reliable numeric progress only; indeterminate ring otherwise.
- Empty, valid, invalid, unavailable, waiting, running, success, cancelled, generic error, and inaccessible-folder states.
- Form state remains in Backend and page instances remain cached.

## 8. Accessibility work

- URL focus routing from Home/command search.
- Resize grips have accessible roles/names.
- Type, quality, extras, lyrics background, buttons, and folder actions use keyboard-accessible shared controls.
- Error/status text accompanies all visual state.

## 9. Tests run with exact commands

```bash
python -m unittest tests.test_task08_media_page -v
python -m unittest discover -s tests -v
python -m compileall -q src tests
git diff --check
```

Changed QML files also passed lexical delimiter checks because `qmllint` is unavailable.

## 10. Passed tests

- Task 08 focused tests: **12/12 passed**.
- Full suite: **81 tests passed with 3 environment-specific skips**.
- Geometry persistence/validation tests passed.
- Canonical URL, structured extras, truthful progress, page persistence, and state coverage passed.
- Compileall, diff check, and QML lexical check passed.

## 11. Failed tests and exact reason

No tests failed. The same three environment-only checks remain skipped: installed Caelestia overlay, user terminal fallback, and missing `qmllint`.

## 12. Screenshots or render evidence

No live Quickshell render is claimed. Source geometry/state tests and backend mutation tests are stored under `docs/yesko-ui/evidence/`.

## 13. Remaining risks

- Screen-coordinate mapping, resize-grip behavior, FolderDialog behavior, TextField paste behavior, and OrbitSelector placement require live Caelestia validation.
- Real downloader output determines whether speed/time can later be displayed; none is fabricated now.
- Task 14 will finish focus containment and full accessibility/theme QA.

## 14. Acceptance-criteria checklist

- [x] Dedicated Media page and 5/7 layout.
- [x] Live stateful lyrics preview.
- [x] Real drag/resize persistence through backend action.
- [x] Transparent/Solid 150×88 selectors.
- [x] Default ghost, dirty confirmation, and Undo.
- [x] Structured downloader in specified order.
- [x] Supported type/quality/audio modes only.
- [x] All extras combinations preserved.
- [x] Shared URL validation controls both error and Start state.
- [x] No fabricated percentage.
- [x] All required empty/loading/error/result states.
- [x] Form/page state persistence.
- [x] Focused and full tests pass.
- [ ] Live Quickshell visual/input validation — blocker documented.

## 15. Confidence percentage

**91% source/backend confidence.** Remaining uncertainty is live QML pointer geometry, renderer behavior, and platform dialogs.
