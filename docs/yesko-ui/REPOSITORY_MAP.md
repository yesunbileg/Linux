# YESKO Control Center — Verified Repository Map

## Baseline identity

- Audited source archive: `YESKO-CONTROL-CENTER(1).zip`
- Git commit: `a086f23 Add independent scroll speed control`
- Product manifest version: `1.0.0`
- CLI entry point: `bin/yesko-control`
- QML integration entry: `qml/yesko/YeskoIntegration.qml`
- Window owner: `qml/yesko/WindowFactory.qml`
- Backend bridge: `qml/yesko/Backend.qml`
- No polling timer exists in the YESKO QML tree; status is one-shot.

## Repository tree by responsibility

| Area | Source of truth | Responsibility |
|---|---|---|
| Product metadata | `manifest.json` | Caelestia requirements, target paths, external commands, snapshot paths |
| CLI | `bin/yesko-control`, `src/yesko_control/cli.py` | `snapshot`, `status`, `action`, `task`, `update` command surface |
| Backend adapters | `src/yesko_control/core.py` | Status adapters, actions, task command validation/streaming |
| Update system | `src/yesko_control/update.py` | Preflight, snapshot, overlay reapply, package update, verification, rollback |
| Privilege broker | `libexec/yesko-auth-broker.c` | Fixed native allowlist and password forwarding to sudo via stdin |
| Shell integration | `qml/yesko/YeskoIntegration.qml` | Super+Y shortcut and `yesko` IPC handler |
| Window lifecycle | `qml/yesko/WindowFactory.qml`, `YeskoWindow.qml`, `ControlCenter.qml` | Singleton window, show/hide/destroy, close flow |
| Navigation | `PageRegistry.qml`, `PageCompRegistry.qml`, `NavPane.qml`, `Pages.qml` | Seven page metadata, page component mapping, search/navigation, page loading |
| QML backend | `qml/yesko/Backend.qml` | Process execution, auth/confirmation state, forms, global task/output state |
| Shared YESKO components | `qml/yesko/components/*.qml` | Action row, dialogs, output, pointer and scroll controls |
| User pages | `qml/yesko/pages/*.qml` | Home, module-driven Input/Media/Power/Network, Maintenance, Tools |
| Tests | `tests/test_backend.py`, `test_integration.py`, `test_update.py` | Backend contracts, installed integration checks, update workflows |

## Seven user-facing pages and real component mapping

| Index | User-facing page | Real QML component | Module/status source |
|---:|---|---|---|
| 0 | Home | `pages/OverviewPage.qml` | Snapshot overview plus battery/network cached module status |
| 1 | Input | `pages/ModulePage.qml` instantiated with `moduleKey: "hotkeys"` | `hotkeys` plus embedded `touchpad` controls |
| 2 | Media | `pages/ModulePage.qml` instantiated with `moduleKey: "media"` | `media` plus embedded `downloads` task form |
| 3 | Power | `pages/ModulePage.qml` instantiated with `moduleKey: "battery"` | `battery` |
| 4 | Network & Security | `pages/ModulePage.qml` instantiated with `moduleKey: "network"` | `network` |
| 5 | Maintenance | `pages/UpdatesPage.qml` | `updates`; diagnostics task uses backend module `health` |
| 6 | Tools | `pages/ToolsPage.qml` | `tools`; Align is a `tools/align` task |

`DownloadsPage.qml` and `HealthPage.qml` are not registered as user-facing pages.

## Page lifecycle

`Pages.qml` creates the selected page with `Component.incubateObject()`. On every navigation change it destroys `currentItem` before creating the new page. A generation counter prevents a late incubator from attaching after rapid navigation, but page-local scroll, expansion, selection and transient visual state are destroyed. Form strings survive only because they are copied into the singleton `Backend.formState` object.

Transition baseline:

- Old container opacity fades out.
- Page is destroyed/recreated.
- New page uses top/bottom anchor margin offset, so motion is vertical.
- `reducedMotion` exists on `Pages.qml` but is not connected by `ControlCenter.qml`; it therefore remains false in the current product.

## Window and close paths

| Trigger/path | Current route | Active-task protection? |
|---|---|---|
| Nexus state close | `NexusState.onClose → ControlCenter.requestClose()` | Yes |
| Visible close icon | `ControlCenter.requestClose()` | Yes |
| Close-task safe button | `WindowFactory.hideForTask()` | Dialog appears first |
| Close-task destructive button | `backend.cancelCurrent(); WindowFactory.close()` | Explicit destructive path |
| Escape in close-task dialog | Directly emits `stopAndClose()` | **No; Escape is destructive** |
| Super+Y shortcut while open | `WindowFactory.toggle() → close()` | **No; bypasses `requestClose()`** |
| IPC `yesko close` | `WindowFactory.close()` | **No; bypasses `requestClose()`** |
| IPC `yesko toggle` while open | `WindowFactory.toggle() → close()` | **No; bypasses `requestClose()`** |
| Direct window destruction/visibility loss | `YeskoWindow.onVisibleChanged → destroy()` | No local guard |
| Backend object destruction | `Backend.Component.onDestruction → cancelCurrent()` | Cancels active transient processes |

`WindowFactory.hideForTask()` destroys only the window while keeping the singleton backend alive, then reopens when `operationFinished` fires. This is intended background-like behavior inside the shell process, not an independent daemon.

## Current operation/task routing

- One global `busy` flag serializes all mutations/tasks.
- One global `operationModule`, `operationLabel`, `operationProgress`, `taskState`, `taskStage`, and `output` serve all pages.
- `OutputCard` routes by module name with two aliases: Media accepts `downloads`; Input accepts `touchpad`.
- Maintenance diagnostics start as module `health`, but the Maintenance `OutputCard` expects `updates`, so diagnostics output is not routed there.
- Snapshot refresh owns module `overview`.
- `statusData` is a single slot; `refreshStatus()` terminates the previous status process, changes `statusModule`, then stores the next response without request IDs.
- `actionProc` and `authProc` refresh whatever `statusModule` happens to be current at completion, rather than the operation's own module.
- `consumeEvent()` accepts backend numeric progress; otherwise it invents update percentages from stage names when `operationKind === "update"`.
- Full authenticated update begins as operation kind `auth`, so the fallback update percentage mapping is not consistently used for that path.

## Status modules and payloads

| Module | Handler | Important payload fields | Current UI consumption |
|---|---|---|---|
| `hotkeys` | `hotkeys_status()` | `health`, `state`, `enabled`, `count`, `bindings`, `snippets[{id,key,text}]` | health/state, enabled, snippet list |
| `touchpad` | `touchpad_status()` | `health`, `state`, `enabled`, `detail`, `pointer{sensitivity,accel_profile,adaptive,scroll_factor}` | enabled and pointer/scroll controls |
| `media` | `media_status()` | `health`, `state`, `floating_visible`, `transparent_background`, `geometry`, `library_available` | visible/background; geometry currently not visualized |
| `downloads` | `downloads_status()` | generic command payload from downloader `--check` | Status is fetched only by unused legacy page; active Media page does not display it |
| `battery` | `battery_status()` | `health`, `state`, `capacity`, `charging_state`, `start_threshold`, `end_threshold`, `full_mode`, `auto_mode` | all core fields shown as text rows |
| `network` | `network_status()` | `health`, `state`, nested `dns` and `sudo` command payloads | nested output/state/ok shown as text rows |
| `updates` | `updates_status()` | `versions`, `compatibility`, `last_backup`, `rollback_available`, `updated_at` | installed package rows, compatibility, backup, rollback |
| `tools` | `tools_status()` | `tools`, `checklist`, `health`, `state` | page requests it but does not display the status fields |
| `health` | `health_status()` | generic doctor self-test payload | no registered page; used by task diagnostics |

## CLI contract

```text
yesko-control snapshot --json
yesko-control status MODULE --json
yesko-control action MODULE ACTION [--param key=value] [--auth-stdin] --json
yesko-control task MODULE ACTION [--param key=value] --json-lines
yesko-control update check|backup|run|reapply|rollback [--snapshot PATH] [--auth-stdin] [--json|--json-lines]
```

Status choices are exactly:

```text
hotkeys touchpad media downloads battery network updates tools health
```

## Caelestia and Qt/QML dependencies

Manifest-required installed QML:

- `modules/nexus/Nexus.qml`
- `modules/nexus/common/PageBase.qml`
- `modules/nexus/common/ToggleRow.qml`
- `components/controls/SearchBar.qml`

Direct imported systems/components include:

- `Caelestia.Config`, `Caelestia.Blobs`
- `qs.components`, `.containers`, `.controls`, `.misc`
- `qs.services`
- `qs.modules.nexus`, `qs.modules.nexus.common`
- Quickshell `FloatingWindow`, `CustomShortcut`, `IpcHandler`
- Quickshell.Io `Process`, `StdioCollector`, `SplitParser`
- QtQuick, Layouts, Controls, Dialogs, Canvas

Concrete shared Caelestia/Nexus controls used include `NexusState`, `PageBase`, `ToggleRow`, `InfoRow`, `SectionHeader`, `SearchBar`, `StyledRect`, `StyledText`, `StyledTextField`, `TextButton`, `IconButton`, `MaterialIcon`, `ConnectedRect`, `VerticalFadeFlickable`, `StateLayer`, `LoadingIndicator`, `CAnim`, and `Anim`.

## Theme bindings

- Main window/background and all cards use the live `Colours.palette` / `Colours.tPalette` roles.
- Typography, rounding, spacing and Nexus geometry use `Tokens`.
- Modal scrims are hard-coded `Qt.rgba(0,0,0,0.48)`.
- No separate YESKO dark/light semantic-role layer exists.
- No fixed hexadecimal UI colors were found in the YESKO QML tree.

## Accessibility and input baseline

Present:

- Sidebar items are Tab-focusable.
- Enter/Space activates sidebar items.
- Up/Down changes selected page.
- Ctrl+K focuses the current sidebar search field.
- Ctrl+R runs a global snapshot refresh.
- Escape cancels Auth and Confirmation dialogs.
- Focus border exists for navigation items.

Missing or incomplete:

- No `Accessible` properties in the YESKO QML tree.
- No `KeyNavigation` declarations.
- No explicit accessible roles/names/descriptions for custom items.
- No modal focus trap or focus-return implementation.
- PointerCurve and ScrollCurve are mouse/wheel only.
- No tooltip component usage.
- Close icon's accessible label is not explicit in YESKO code.
- Close-task Escape behavior is destructive.
- Reduced-motion property is not connected to system/user preference.

## Hard-coded visual/motion baseline

- Close icon press scale: `0.8`.
- Modal scrim opacity: `0.48`.
- Auth/confirmation dialog width caps: 440/520 px; close-task 480 px.
- Pointer/scroll controls: fixed 178/150 px heights, 18 px drag points, 11 px raw text labels.
- Page transition durations are inherited from Caelestia `Anim` presets rather than specified locally.
- `ActionRow.reducedMotion` exists but is unused.

## Raw/developer-facing language found in current UI

Examples that should later be simplified or moved to technical details:

- `Raw event reader; blocks while idle`
- `Pointer acceleration curve`
- `Compatibility preflight`
- `Check Nexus components and overlay anchors`
- `Reapply YESKO overlay`
- `Snapshot, update, reapply and verify`
- `Custom layer`
- `PNG frame folder`
- `Anchor X`, `Foot line`, `Preset`, `Range`, `Preview FPS`
- legacy page: `one-shot task`, `transient runner`

## Baseline repository anomaly

The archive contains `.git` metadata whose index tracks `runtime/.gitkeep`, but the ZIP omitted that empty file. It was restored as an empty tracked placeholder before creating the audit checkpoint. This does not alter runtime behavior.
