# Final File Inventory

This document records the repository changes that produced the release. The authoritative packaged-file inventory is `RELEASE_MANIFEST.json` inside the final ZIP; `CHECKSUMS.sha256` provides a second hash list.

## Modified tracked files

- `README.md`
- `qml/yesko/Backend.qml`
- `qml/yesko/ControlCenter.qml`
- `qml/yesko/NavPane.qml`
- `qml/yesko/PageCompRegistry.qml`
- `qml/yesko/PageRegistry.qml`
- `qml/yesko/Pages.qml`
- `qml/yesko/WindowFactory.qml`
- `qml/yesko/YeskoWindow.qml`
- `qml/yesko/components/AuthDialog.qml`
- `qml/yesko/components/CloseTaskDialog.qml`
- `qml/yesko/components/ConfirmationDialog.qml`
- `qml/yesko/components/OutputCard.qml`
- `qml/yesko/pages/OverviewPage.qml`
- `qml/yesko/pages/ToolsPage.qml`
- `qml/yesko/pages/UpdatesPage.qml`
- `src/yesko_control/cli.py`
- `src/yesko_control/core.py`
- `src/yesko_control/update.py`
- `tests/test_integration.py`

## Removed verified legacy files

- `qml/yesko/components/ActionRow.qml`
- `qml/yesko/pages/DownloadsPage.qml`
- `qml/yesko/pages/HealthPage.qml`
- `qml/yesko/pages/ModulePage.qml`

## Created release source, tests, assets, tools, and documentation

### `docs/`

- `docs/yesko-ui/BACKEND_UI_CONTRACT.md`
- `docs/yesko-ui/BASELINE_TEST_RESULTS.md`
- `docs/yesko-ui/DESIGN_SYSTEM.md`
- `docs/yesko-ui/FINAL_FILE_INVENTORY.md`
- `docs/yesko-ui/FINAL_IMPLEMENTATION_REPORT.md`
- `docs/yesko-ui/INSTALL_AND_RUN.md`
- `docs/yesko-ui/KNOWN_RISKS.md`
- `docs/yesko-ui/LEGACY_UNUSED_CANDIDATES.md`
- `docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md`
- `docs/yesko-ui/MASTER_BLUEPRINT_SOURCE.md`
- `docs/yesko-ui/REPOSITORY_MAP.md`
- `docs/yesko-ui/REQUIREMENT_COMPLIANCE_MATRIX.md`
- `docs/yesko-ui/RUNTIME_CAPABILITIES.md`
- `docs/yesko-ui/SHARED_COMPONENTS.md`
- `docs/yesko-ui/TASK_STATUS.md`
- `docs/yesko-ui/USER_JOURNEY_MATRIX.md`
- `docs/yesko-ui/task-reports/TASK_01_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_02_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_03_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_04_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_05_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_06_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_07_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_08_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_09_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_10_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_11_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_12_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_13_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_14_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_15_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_16_RESULT.md`
- `docs/yesko-ui/task-reports/TASK_17_RESULT.md`

### `qml/`

- `qml/yesko/CommandRegistry.qml`
- `qml/yesko/assets/ASSET_PIPELINE.md`
- `qml/yesko/assets/asset-metadata.json`
- `qml/yesko/assets/asset-qa.json`
- `qml/yesko/assets/svg/input/input_keyboard_deck_back.svg`
- `qml/yesko/assets/svg/input/input_keyboard_deck_highlight.svg`
- `qml/yesko/assets/svg/input/input_keyboard_deck_surface.svg`
- `qml/yesko/assets/svg/input/input_touchpad_frame.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_back.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_check.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_edge.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_error.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_highlight.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_surface.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_layer_warning.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_snapshot_card.svg`
- `qml/yesko/assets/svg/maintenance/maintenance_tool_spark.svg`
- `qml/yesko/assets/svg/network/network_clock_hand.svg`
- `qml/yesko/assets/svg/network/network_clock_ticks.svg`
- `qml/yesko/assets/svg/network/network_computer_back.svg`
- `qml/yesko/assets/svg/network/network_computer_glass.svg`
- `qml/yesko/assets/svg/network/network_computer_screen.svg`
- `qml/yesko/assets/svg/network/network_globe_back.svg`
- `qml/yesko/assets/svg/network/network_globe_glass.svg`
- `qml/yesko/assets/svg/network/network_globe_grid.svg`
- `qml/yesko/assets/svg/network/network_lock_body.svg`
- `qml/yesko/assets/svg/network/network_lock_shackle.svg`
- `qml/yesko/assets/svg/network/network_shield_back.svg`
- `qml/yesko/assets/svg/network/network_shield_check.svg`
- `qml/yesko/assets/svg/network/network_shield_front.svg`
- `qml/yesko/assets/svg/network/network_shield_inner.svg`
- `qml/yesko/assets/svg/network/network_shield_warning.svg`
- `qml/yesko/assets/svg/optimized/layer_template.svg`
- `qml/yesko/assets/svg/power/power_battery_glass_highlight.svg`
- `qml/yesko/assets/svg/power/power_battery_inner_mask.svg`
- `qml/yesko/assets/svg/power/power_battery_lightning.svg`
- `qml/yesko/assets/svg/power/power_battery_shadow.svg`
- `qml/yesko/assets/svg/power/power_battery_shell_back.svg`
- `qml/yesko/assets/svg/power/power_battery_shell_front.svg`
- `qml/yesko/assets/svg/power/power_battery_shield.svg`
- `qml/yesko/assets/svg/power/power_battery_terminal.svg`
- `qml/yesko/assets/svg/power/power_ring_arrow_forward.svg`
- `qml/yesko/assets/svg/power/power_ring_arrow_return.svg`
- `qml/yesko/assets/svg/power/power_ring_ticks.svg`
- `qml/yesko/assets/svg/source/layer_template.svg`
- `qml/yesko/assets/svg/tools/tools_claude.svg`
- `qml/yesko/assets/svg/tools/tools_codex.svg`
- `qml/yesko/assets/svg/tools/tools_gemini.svg`
- `qml/yesko/assets/svg/tools/tools_syncthing.svg`
- `qml/yesko/components/AdvancedDrawer.qml`
- `qml/yesko/components/AuthSheet.qml`
- `qml/yesko/components/CommandPalette.qml`
- `qml/yesko/components/ConfirmSheet.qml`
- `qml/yesko/components/EmptyState.qml`
- `qml/yesko/components/FocusRing.qml`
- `qml/yesko/components/GaugeArc.qml`
- `qml/yesko/components/GlassPanel.qml`
- `qml/yesko/components/HeroStage.qml`
- `qml/yesko/components/InlineMessage.qml`
- `qml/yesko/components/LoadingSkeleton.qml`
- `qml/yesko/components/ModeTile.qml`
- `qml/yesko/components/OrbitSelector.qml`
- `qml/yesko/components/ResponsiveGrid.qml`
- `qml/yesko/components/StatusBadge.qml`
- `qml/yesko/components/StatusNode.qml`
- `qml/yesko/components/TaskDrawer.qml`
- `qml/yesko/components/TaskPill.qml`
- `qml/yesko/components/Tooltip.qml`
- `qml/yesko/components/VisualActionButton.qml`
- `qml/yesko/components/VisualIconButton.qml`
- `qml/yesko/design/AssetPreview.qml`
- `qml/yesko/design/ComponentPreview.qml`
- `qml/yesko/design/DesignMetrics.qml`
- `qml/yesko/design/DesignPreview.qml`
- `qml/yesko/design/MotionTokens.qml`
- `qml/yesko/design/ThemeRoles.qml`
- `qml/yesko/pages/InputPage.qml`
- `qml/yesko/pages/MediaPage.qml`
- `qml/yesko/pages/NetworkSecurityPage.qml`
- `qml/yesko/pages/PowerPage.qml`
- `qml/yesko/visuals/AlignCanvas.qml`
- `qml/yesko/visuals/BatteryHero.qml`
- `qml/yesko/visuals/CoreOrb.qml`
- `qml/yesko/visuals/DownloadVisual.qml`
- `qml/yesko/visuals/KeyboardDeck.qml`
- `qml/yesko/visuals/LauncherDock.qml`
- `qml/yesko/visuals/LyricsPreview.qml`
- `qml/yesko/visuals/MaintenanceStack.qml`
- `qml/yesko/visuals/NetworkShield.qml`
- `qml/yesko/visuals/SudoClock.qml`
- `qml/yesko/visuals/TouchpadPreview.qml`

### `tests/`

- `tests/test_task02_safety_state.py`
- `tests/test_task03_design_system.py`
- `tests/test_task04_components_assets.py`
- `tests/test_task05_global_shell.py`
- `tests/test_task06_home_page.py`
- `tests/test_task07_input_page.py`
- `tests/test_task08_media_page.py`
- `tests/test_task09_power_page.py`
- `tests/test_task10_network_security.py`
- `tests/test_task11_maintenance.py`
- `tests/test_task12_tools.py`
- `tests/test_task13_assets.py`
- `tests/test_task14_motion_accessibility.py`
- `tests/test_task15_normalization_errors.py`
- `tests/test_task16_release_qa.py`
- `tests/test_task17_release.py`

### `tools/`

- `tools/analyze_qml_references.py`
- `tools/build_release.py`
- `tools/generate_static_layout_evidence.py`
- `tools/validate_package.py`
- `tools/validate_qml_imports.py`
- `tools/validate_qml_source.py`
- `tools/validate_yesko_assets.py`
- `tools/verify_release.py`

## Evidence files

- **502 files** under `docs/yesko-ui/evidence/`. Exact names, sizes, and SHA-256 hashes are in the release manifest.
- Major sets: task test logs, QML/import/package/reachability checks, 43 SVG validation/render records, and 70 watermarked static layout-contract diagrams.

## Development artifacts excluded from the final release

- **16 task checkpoint archives/files** under `artifacts/`; the release builder excludes the entire directory.
- Python/QML caches, compiled bytecode, temporary staging trees, compiled broker output, Git metadata, and user-machine runtime files.
