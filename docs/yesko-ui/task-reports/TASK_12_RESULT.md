# TASK 12 RESULT — Tools: Launcher Dock and Zugeer Align Canvas

## 1. Objective

Replace the Tools action-row page with a visual launcher dock and a direct-manipulation Zugeer Align canvas that uses real local PNG metadata, hides unsupported options, and remains fully usable with mouse and keyboard.

## 2. Repository findings

The existing Tools status grouped all AI CLIs into one boolean and treated missing optional tools as a degraded whole-module state. Zugeer Align accepted raw source, anchor, range, and FPS parameters but exposed no backend frame-list or image-metadata action, so a visual frame canvas could not truthfully render a selected sequence. The installed align command exposes no verified safe output-path option. Therefore this task added a read-only structured PNG enumeration action and did not invent an editable output destination.

## 3. Files changed

- `src/yesko_control/core.py`
- `qml/yesko/pages/ToolsPage.qml`
- `qml/yesko/assets/asset-metadata.json`
- `docs/yesko-ui/TASK_STATUS.md`

## 4. Files created

- `qml/yesko/visuals/LauncherDock.qml`
- `qml/yesko/visuals/AlignCanvas.qml`
- Four original SVG launcher assets under `qml/yesko/assets/svg/tools/`
- `tests/test_task12_tools.py`
- Task 12 evidence, report, and checkpoint files

## 5. Files intentionally unchanged

- The actual Zugeer Align command and its verified CLI flags.
- Syncthing service startup and browser opening behavior.
- Codex, Claude, and Gemini terminal-launch behavior.
- Global task/confirmation/authentication infrastructure.
- The seven-page registry and cached page host.
- Output-path behavior, because the current backend command has no verified `--output` contract.

## 6. Backend contracts used

`tools/status` now reports individual availability for:

- `align`
- `doctor`
- `syncthing`
- `codex`
- `claude`
- `gemini`
- `terminal`
- compatibility field `ai_cli`

Only required YESKO tools (`align` and `doctor`) determine whole-module health. Optional launchers remain accurately available/unavailable without falsely marking the system broken.

A new non-privileged `tools/frame_list` action:

- validates the selected directory;
- natural-sorts PNG names;
- reads PNG IHDR dimensions without decoding arbitrary image content;
- skips unreadable/invalid PNG files;
- caps returned frames at 500 by default and 2,000 maximum;
- returns source, count, discovered count, invalid count, returned count, truncation state, and structured frame records.

The Align task continues using verified parameters:

- `source`
- `anchor`
- `anchor_x`
- `foot_line`
- `preset`
- `range`
- `fps`

## 7. UI states implemented

- Full-width four-tile launcher dock with Syncthing, Codex, Claude, and Gemini.
- Distinct original 48 px geometric icons.
- 150–180 × 124 px launcher tiles, 16 px gap, two-column compact wrapping.
- Installed, not installed, and opening states.
- Unavailable tools are visibly disabled and do not expose a misleading Open action.
- Responsive 8/4 Align layout with 520/650/760 × 360/440/520 canvas sizing.
- Real selected PNG preview preserving aspect ratio.
- Optional three-frame onion-skin context, disabled under reduced motion or when hidden.
- 2 px draggable vertical anchor with 24 × 32 handle.
- 2 px draggable horizontal foot line with 32 × 24 handle.
- Keyboard adjustment by 1 px and Shift adjustment by 10 px.
- Center marker and frame counter.
- Timeline ticks, current-frame marker, two range handles, and protected `start <= end` behavior.
- Current frame remains inside the selected range.
- Visual FPS choices: 8, 12, 24, 30, 60.
- Advanced exact X, foot line, raw range, custom FPS, and jump preset.
- Empty folder, loading skeleton, unreadable folder, no readable PNG, invalid PNG skip, and truncation-warning states.
- Source folder and all alignment form values persist through the shared backend form state.
- Output-path limitation is stated honestly instead of presenting a nonfunctional control.

## 8. Accessibility work

- Launcher tiles expose accessible button roles, names, installed-state descriptions, keyboard focus, and Enter/Space activation.
- Anchor, foot line, range start, and range end expose slider roles, names, current values, focus, and arrow-key control.
- Exact values appear near the active visual handle while adjusting.
- Controls retain visible focus and minimum target geometry.
- Hover/press movement is removed under reduced motion.
- Onion-skin decorative context is paused when the page is hidden and removed under reduced motion.
- Empty/error text and unavailable labels ensure status is not color-only.

## 9. Tests run with exact commands

```bash
python -m unittest tests.test_task12_tools -v
python -m unittest discover -s tests -v
python -m compileall -q src tests
git diff --check
```

Changed QML files passed lexical delimiter validation. All four Tools SVG files passed XML, `viewBox`, metadata, no-raster, and no-text validation. `qmllint` remains unavailable in this container.

## 10. Passed tests

- Task 12 focused tests: **12/12 passed**.
- Full suite: **129 tests passed with 3 environment-specific skips**.
- Dedicated page/visual use, exact responsive layout, launcher geometry/states/motion, SVG registration, optional-tool health behavior, natural frame ordering, PNG dimension parsing, invalid-file skipping, truncation, anchor/foot/timeline/range/FPS interaction, Advanced fields, no invented output control, backend routing, availability guards, accessibility, hidden-page behavior, and reduced motion passed.
- Python compileall, Git diff validation, QML lexical validation, and SVG validation passed.

## 11. Failed tests and exact reason

No tests failed. Three pre-existing integration tests remain skipped because the container does not contain the user’s installed Caelestia overlay, terminal fallback path, or `qmllint` executable.

## 12. Screenshots or render evidence

No live Quickshell render is claimed. Source geometry, structured PNG metadata tests, interaction-contract tests, lexical checks, and SVG validation evidence are stored under `docs/yesko-ui/evidence/`.

## 13. Remaining risks

- Real Quickshell image loading, FolderDialog URI behavior, drag-handler feel, text metrics, and actual Align command output require the user’s Arch/Caelestia environment.
- The visual canvas supports PNG sequences only because that is the verified frame format requested by the blueprint.
- The first 500 readable frames are returned by default; large-sequence paging is not added because it was not required and could complicate range semantics.
- Output destination remains controlled by the installed Align CLI until a verified backend flag exists.
- Task 13 will perform cross-page SVG/2.5D asset completeness and renderer-compatibility review.

## 14. Acceptance-criteria checklist

- [x] Full-width visual launcher dock.
- [x] Four distinct tool icons and installed/unavailable/active states.
- [x] No misleading Open action for unavailable tools.
- [x] 520/650/760 × 360/440/520 Align canvas.
- [x] Real local PNG enumeration and aspect-ratio preview.
- [x] Onion-skin context only when useful and motion allowed.
- [x] Draggable/keyboard anchor and foot line with exact handles.
- [x] Timeline, current marker, non-crossing range handles, and frame preservation.
- [x] Visual 8/12/24/30/60 FPS selection.
- [x] Exact/custom controls in Advanced.
- [x] Internal/unsupported output path not fabricated.
- [x] Mouse, keyboard, focus, accessible-role, reduced-motion, and hidden-page behavior.
- [x] Focused and full regression tests pass.
- [ ] Live Quickshell visual/input validation — environment blocker documented.

## 15. Confidence percentage

**94% source/backend confidence.** Remaining uncertainty is live Quickshell rendering, the user’s actual PNG sequence performance, and the installed Zugeer Align executable behavior.
