# Live Caelestia Validation Checklist

This checklist contains the work that cannot be honestly completed in the container. Record screenshots/logs on the user's actual Arch/Hyprland/Caelestia machine.

## Environment

- [ ] Confirm Caelestia/Quickshell version and import paths.
- [ ] Run `qmllint` against the installed overlay with the Caelestia import root.
- [ ] Confirm `Super+Y`, IPC open/close/toggle, and window X all route through protected close logic.
- [ ] Confirm dark and light palettes.
- [ ] Test 100%, 125%, 150%, and 200% display scaling where available.
- [ ] Test 1024×680, 1360×840, 1680×980 or the nearest real sizes.

## Global shell

- [ ] Seven navigation pages only.
- [ ] Compact rail and full sidebar.
- [ ] Ctrl+K searches actions/settings and does not directly run dangerous actions.
- [ ] Ctrl+R refreshes the current page.
- [ ] Task pill/drawer remains during navigation.
- [ ] Escape closes dialogs safely and returns focus.
- [ ] Screen reader announces meaningful names/status where available.
- [ ] Reduced-motion desktop preference is detected; visual alternatives remain understandable.

## Home

- [ ] Unknown module is not shown healthy.
- [ ] Warning node routes to the exact Power/Network control.
- [ ] Quick actions use the same confirmation/auth flows as pages.

## Input

- [ ] Add/edit/delete snippet without seeing an internal ID.
- [ ] Real hotkey save/delete/regenerate/probe.
- [ ] Pointer/scroll presets affect the actual touchpad as described.
- [ ] Calibration can be started and safely closed/cancelled.

## Media

- [ ] Lyrics overlay visibility/background/geometry matches live state.
- [ ] Drag/resize persists after page switching and shell reopen.
- [ ] Download valid/invalid URLs agree with button enabled state.
- [ ] Test all eight subtitles/thumbnail/cover combinations.
- [ ] Reliable progress shows percent; unknown progress remains indeterminate.
- [ ] Closing during download follows the intended close policy.

## Power

- [ ] Battery fill equals the real exact percentage.
- [ ] Charging/discharging/unknown states are accurate.
- [ ] Safe 80%, Full 100%, and Auto 100→80 preview before confirmation.
- [ ] Backend success confirms the new mode; failure returns to the old mode.
- [ ] Actual battery thresholds match the UI after refresh.

## Network & Security

- [ ] DNS Standard/Managed/Healthy/Failed states match real resolver state.
- [ ] Enable/test/disable/rollback preserves connectivity on failure.
- [ ] Sudo configured policy is not confused with active cache time.
- [ ] Lock now clears the real sudo cache.

## Maintenance

- [ ] Update shows six real stages without fake percentage.
- [ ] Snapshot is created before update.
- [ ] Failed update exposes the real snapshot/rollback path.
- [ ] Selecting rollback does not restore with one click.
- [ ] Current-state safety snapshot is created before restoration.
- [ ] Diagnostics appears in global task UI and Maintenance history.

## Tools

- [ ] Installed/uninstalled state for Syncthing, Codex, Claude, Gemini.
- [ ] Launchers open the correct real programs.
- [ ] Frame folder enumeration, invalid PNG filtering, truncation notice.
- [ ] Anchor/foot-line/range/FPS work by mouse and keyboard.
- [ ] Real align output matches the visual settings.

## Evidence to save

- [ ] `qmllint` command and output.
- [ ] One screenshot per page in dark and light theme.
- [ ] Compact and wide screenshots.
- [ ] Loading, warning, and error examples.
- [ ] Logs for battery, DNS, sudo, update, rollback, and download failure paths with secrets removed.
- [ ] Final installed-overlay hash comparison.
