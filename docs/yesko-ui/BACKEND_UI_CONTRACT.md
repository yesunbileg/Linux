# YESKO Control Center — Verified Backend/UI Contract

## Conventions

- **Owner page** is where the result should appear in the seven-page UI.
- **Privilege** reflects both Python's `PRIVILEGED_ACTIONS` and the native broker allowlist.
- **Cancellable** means the current QML runner can receive SIGTERM; quick one-shot actions may finish before cancellation is meaningful.
- Current close behavior is documented, not endorsed.
- `refreshStatus` currently refreshes the globally selected `statusModule`, which can differ from the action module.

## Registered status operations

| Module | Command | Owner page | Privilege | Reliable progress | Primary success/failure source |
|---|---|---|---|---|---|
| all | `snapshot --json` | Home/global | none | no | aggregated status handlers and JSON `ok` |
| hotkeys | `status hotkeys --json` | Input | none | no | hotkey CLI plus local config/snippet scan |
| touchpad | `status touchpad --json` | Input | none | no | touchpad CLI plus `hypr-user.lua` parsing |
| media | `status media --json` | Media | none | no | local lyrics JSON and library executable existence |
| downloads | `status downloads --json` | Media | none | no | downloader `--check` exit/output |
| battery | `status battery --json` | Power | none | no | battery CLI status output parsing |
| network | `status network --json` | Network & Security | none | no | DNS and sudo status commands |
| updates | `status updates --json` | Maintenance | none | no | integration checks, package query, snapshot directory |
| tools | `status tools --json` | Tools | none | no | command/CLI availability and legacy checklist read |
| health | `status health --json` | Maintenance | none | no | doctor `--self-test` |

## Visible application actions/tasks

| UI label/control | Module/action | Owner page | Parameters | Privilege | Confirmation | Status refresh expected | Cancellable / close policy | Progress | Result source |
|---|---|---|---|---|---|---|---|---|---|
| Lock sudo | `network/sudo_lock` action | Home + Network | none | none in Python; native broker also contains route but UI uses unprivileged CLI route | no | network | quick action; current global close guard only if still busy | none | sudo-session exit/output |
| Safe 80% | `battery/safe` action | Home + Power | none | yes | yes | battery intended; current code refreshes global `statusModule` | auth process can be signalled; confirm-cancel intended | none | broker/battery CLI |
| Refresh all status | `snapshot` | Home/global | none | no | no | full snapshot | signalable while running | none | aggregated snapshot JSON |
| Enable text hotkeys | `hotkeys/enable` | Input | none | no | no | hotkeys | quick action | none | atomic config edit + Hyprland reload |
| Disable text hotkeys | `hotkeys/disable` | Input | none | no | no | hotkeys | quick action | none | atomic config edit + Hyprland reload |
| Enable touchpad gestures | `touchpad/enable` | Input | none | no | no | touchpad | quick action | none | touchpad CLI |
| Disable touchpad gestures | `touchpad/disable` | Input | none | no | no | touchpad | quick action | none | touchpad CLI |
| Apply adaptive curve | `touchpad/pointer_set` | Input | `profile=adaptive`, `sensitivity` | no | no | touchpad | quick action | none | config edit + `hyprctl reload` |
| Use precise 1:1 | `touchpad/pointer_set` | Input | `profile=flat`, `sensitivity=1.0` | no | no | touchpad | quick action | none | config edit + `hyprctl reload` |
| Reset pointer | `touchpad/pointer_set` | Input | currently same as precise 1:1 | no | no | touchpad | quick action | none | config edit + `hyprctl reload` |
| Apply scroll speed | `touchpad/scroll_set` | Input | `factor` | no | no | touchpad | quick action | none | config edit + `hyprctl reload` |
| Reset scroll | `touchpad/scroll_set` | Input | `factor=0.30` | no | no | touchpad | quick action | none | config edit + `hyprctl reload` |
| Select/Edit snippet | UI-only form state | Input | hidden backend `id`, visible key/text | no | no | none | not an operation | none | local QML form state |
| Save snippet | `hotkeys/snippet_save` | Input | `key`, `text`, optional hidden `id` | no | no | hotkeys | quick action | none | imported hotkey backend mutation |
| Delete snippet | `hotkeys/snippet_delete` | Input | hidden `id` | no | yes | hotkeys | quick action | none | imported hotkey backend mutation |
| Rebuild hotkeys | `hotkeys/regenerate` | Input | none | no | no | hotkeys | quick action | none | hotkey CLI output |
| Test hotkeys safely | `hotkeys/probe` | Input | none | no | no | hotkeys | quick action | none | hotkey CLI output |
| Calibrate touchpad | `touchpad/calibrate` | Input | none | no | no | touchpad | launches detached terminal; not controlled after launch | none | successful terminal launch only |
| Floating lyrics toggle | `media/show` or `media/hide` | Media | none | no | no | media | quick action | none | atomic lyrics-state JSON update |
| Solid background toggle | `media/background_on` or `background_off` | Media | none | no | no | media | quick action | none | atomic lyrics-state JSON update |
| Reset lyrics geometry | `media/reset` | Media | none | no | current action metadata does not mark dangerous | media | quick action | none | atomic lyrics-state JSON update |
| Open local lyrics library | `media/library` | Media | none | no | no | media | quick command | none | lyrics library `--list` output; despite label, it does not open a GUI |
| Start download | `downloads/download` task | Media | `url`, `output`, `mode`, `extras` | no | no | no automatic module refresh | task process group is cancellable; current close can hide or cancel depending path | only line events, no reliable numeric percent | downloader output and exit code |
| Browse download folder | UI-only FolderDialog | Media | selected folder path | no | no | none | not an operation | none | QML dialog result |
| Full 100% | `battery/full` action | Power | none | yes | yes | battery intended | auth process signalable; confirm-cancel intended | none | native broker/battery CLI |
| Auto 100→80 | `battery/auto` action | Power | none | yes | yes | battery intended | auth process signalable | none | native broker/battery CLI |
| Install auto-switch timer | `battery/install_timer` action | Power | none | yes | yes | battery intended | auth process signalable | none | native broker/battery CLI |
| Test DNS | `network/dns_check` action | Network & Security | none | no | no | network | quick action | none | DNS CLI output |
| Enable managed DNS | `network/dns_on` action | Network & Security | none | yes | yes | network intended | auth process signalable | none | native broker/DNS CLI |
| Disable managed DNS | `network/dns_off` action | Network & Security | none | yes | yes | network intended | auth process signalable | none | native broker/DNS CLI |
| Restore previous DNS | `network/dns_rollback` action | Network & Security | none | yes | yes | network intended | auth process signalable | none | native broker/DNS CLI |
| Sudo timeout 5 min | `network/sudo_5` action | Network & Security | none | yes | yes | network intended | auth process signalable; broker intentionally keeps sudo ticket | none | native broker/sudo-session |
| Sudo timeout 15 min | `network/sudo_15` action | Network & Security | none | yes | yes | network intended | same | none | native broker/sudo-session |
| Sudo timeout 30 min | `network/sudo_30` action | Network & Security | none | yes | yes | network intended | same | none | native broker/sudo-session |
| Reset sudo policy | `network/sudo_reset` action | Network & Security | none | yes | yes | network intended | auth process signalable | none | native broker/sudo-session |
| Compatibility check | `update check` | Maintenance | none | no | no | no automatic refresh | quick action | none | `preflight()` JSON |
| Reapply YESKO overlay | `update reapply` | Maintenance | none in CLI path | no UI auth | no | no automatic refresh | can be signalled while QML process runs | none | overlay install/patch/build/verification |
| Create backup | `update backup` | Maintenance | none | no | no | no automatic refresh | can be signalled while QML process runs | none | snapshot creation result |
| Full GUI update | `update run --auth-stdin --json-lines` | Maintenance | password on stdin | update auth broker | yes + auth | updates should refresh after completion but current task path does not | cancellable task; confirm-cancel intended | truthful stages exist; current QML may fabricate numeric percentages | update event stream |
| Rollback latest update | `update rollback --json` | Maintenance | latest snapshot or optional CLI `--snapshot` (UI sends latest only) | no | yes | updates intended | action process signalable; current confirmation says current state preserved but code does not create a new pre-rollback snapshot | none | rollback metadata/result |
| Run diagnostics | `health/full` task | Maintenance | none | no | no | none | process group cancellable | line events only | doctor output/exit |
| Choose frame folder | UI-only FolderDialog | Tools | selected `source` | no | no | none | not operation | none | QML dialog |
| Align frames | `tools/align` task | Tools | `source`, `anchor`, optional `anchor_x`, `foot_line`, `preset`, `range`, `fps` | no | no | no automatic refresh | process group cancellable | line events only | Zugeer Align output/exit |
| Open Syncthing | `tools/syncthing` action | Tools | none | no | no | tools | quick action; spawned browser detached | none | service start then `xdg-open` launch |
| Open Codex | `tools/ai_codex` action | Tools | none | no | no | tools | terminal process detached after launch | none | executable/terminal availability and launch |
| Open Claude | `tools/ai_claude` action | Tools | none | no | no | tools | detached | none | executable/terminal availability and launch |
| Open Gemini | `tools/ai_gemini` action | Tools | none | no | no | tools | detached | none | executable/terminal availability and launch |

## Native privilege allowlist

The Python allowlist contains:

```text
battery/full
battery/safe
battery/auto
battery/install_timer
network/dns_on
network/dns_off
network/dns_rollback
network/sudo_5
network/sudo_15
network/sudo_30
network/sudo_reset
```

The compiled C broker routes the same mutations and additionally contains routes for `network/sudo_lock` and `updates/authorize`. The normal QML `sudo_lock` action does not use the broker. The full update uses the broker through `_authenticate_update()` and `updates/authorize`.

Passwords are read only by the C broker from stdin, forwarded to `sudo -S`, then wiped. QML clears the password field before submitting. Python inherits stdin and does not parse the password.

## Task command validation

### Download

- URL: current backend regex `https?://[^\s]+`.
- Mode: `video-1080`, `video-720`, `video-480`, `video-best`, `audio-m4a`, `audio-mp3`, `playlist`.
- Extras currently accepted: `none`, `thumbnail`, `subs`, `thumbnail-subs`, `cover`, `cover-thumbnail`.
- Missing combinations: `cover-subs` and `cover-thumbnail-subs`.
- Output directory is created automatically.

### Align

- Source must be an existing directory.
- Anchor: `left` or `center`.
- `anchor_x`, `foot_line`, `fps`: positive integer text.
- Range: `start:end` digits.
- Preset: only `jump`.

### Health tasks

- `health/full` → doctor `--full`
- `health/touchpad` → touchpad `--self-test`
- `health/hotkeys` → hotkey `--probe`

## UI-only/global controls

| Control | Current behavior |
|---|---|
| Sidebar search / Ctrl+K | Filters page label + description only |
| Sidebar selection | Changes `NexusState.currentPageIdx` |
| Ctrl+R | Runs full snapshot, not current page status |
| Task pill text area | Shows global operation label, numeric/fallback stage and start time |
| Stop task | Sends SIGTERM to any active snapshot/action/auth/task process |
| Close icon | Protected through `requestClose()` |
| Continue task | Destroys window, keeps singleton backend, reopens after operation finish |
| Stop and close | Cancels process and destroys window |
| Escape in close-task dialog | Currently same as Stop and close |
| Auth Cancel | Clears password and pending operation |
| Auth Continue | Sends password via stdin |
| Confirmation Cancel/Confirm | Cancels pending operation or advances to auth/action |

## Known contract mismatches for later tasks

- QML invalid-URL error uses a differently escaped regex than the Start button/backend.
- Download extras UI cannot encode all selected combinations.
- Maintenance diagnostics owner page is not represented separately from module.
- Status requests have no request IDs/cache per module.
- Update stage events are real, but QML contains fabricated fallback percentages and a fake step-state function.
- `statusModule` refresh after mutation is not tied to the mutation module.
- Rollback confirmation text claims current state preservation that `rollback()` does not create itself.
