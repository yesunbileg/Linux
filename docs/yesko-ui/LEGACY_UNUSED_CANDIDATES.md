# YESKO Control Center — Legacy and Unused Candidates

This is an audit list only. Nothing in this list was deleted during Task 01.

| Candidate | Evidence | Risk / next decision |
|---|---|---|
| `qml/yesko/pages/DownloadsPage.qml` | Not referenced by `PageCompRegistry.qml`; Media download UI is embedded in `ModulePage.qml` | Safe removal candidate after confirming no external dynamic loader uses the type name |
| `qml/yesko/pages/HealthPage.qml` | Not referenced by `PageCompRegistry.qml`; diagnostics moved to Maintenance | Same verification required before removal |
| `ModulePage.qml` loader branch `moduleKey === "touchpad"` | No registered page instantiates `ModulePage` with `touchpad`; touchpad UI is embedded under Input/hotkeys | Dead branch candidate or should be converted into a real shared Input subcomponent |
| `manifest.json state.other_checklist` | UI no longer shows Other checklist | Remove only after migration/compatibility decision |
| `tools_status().checklist` | Returned but not consumed by registered Tools page | Dead payload candidate |
| `tools/checklist_toggle` action | No visible caller in registered QML | Dead action candidate; verify external CLI users before removal |
| `ToolsPage.qml readonly property data` | Declared but not consumed | Safe local cleanup candidate |
| `ActionRow.reducedMotion` | Declared but unused | Replace with shared motion policy or remove after new component system |
| `Pages.reducedMotion` | Exists but is never bound by `ControlCenter` | Not effective; wire to real setting in later task |
| `ControlCenter.signal close` and `YeskoWindow.onClose` connection | Signal is declared/connected but no `root.close()` emission exists | Likely legacy route; verify Nexus expectations before removal |
| `Backend.lastResult` | Stored after snapshot/actions but not consumed by current registered QML | May become useful for structured result history; do not delete yet |
| `DownloadsPage`/`HealthPage` OutputCard without `moduleName` | Would normally not route matching output | Additional evidence these pages are stale/incomplete |
| Sidebar permanent descriptions/categories | Current seven pages still use old grouped-list mechanics | Replace in shell redesign, not delete in audit |

## Not classified as unused

- `hotkeys.snippets[].id`: intentionally hidden from the visible user but required by backend edit/delete identity.
- `media.geometry`: not currently rendered, but required by the requested visual lyrics editor.
- `updates.compatibility`, snapshot metadata, diagnostics module: required by future redesign.
- `libexec/yesko-auth-broker`: actively tested and required for privileged actions.
