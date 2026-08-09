# Overall UX Verdict

YESKO is visually coherent with Caelestia, but it is not yet UX-production-ready. The underlying style is calm and consistent; the main weaknesses are information architecture, action discoverability, keyboard operation, misleading state presentation, and several controls placed outside the user’s reading flow.

Audit basis: registered QML page graph, reusable components, interaction/state code, and live inspection of all ten root pages at the current 1075×604 logical window size. No project files were modified; `git status` remains clean.

| Area | Score |
|---|---:|
| Clean | 6/10 |
| Minimal | 5/10 |
| Intuitive | 5/10 |
| Low-friction | 4/10 |
| Visual hierarchy | 5/10 |
| Consistency | 6/10 |
| Discoverability | 4/10 |
| Feedback | 5/10 |
| Accessibility | 3/10 |
| Desktop usability | 4/10 |

# Global Problems

## 1. Closing a pending confirmation can still hide an unusable flow

**Problem:** The close-task dialog offers “Continue task” even while confirmation or authentication is waiting.

**Evidence:** [CloseTaskDialog.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/components/CloseTaskDialog.qml:59) always displays that action. [ControlCenter.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/ControlCenter.qml:219) then hides the window and waits for completion, although no process has started.

**User impact:** The confirmation/password UI becomes invisible, the request remains pending, and the user cannot finish it.

**Recommended direction:** During pending confirmation/authentication, offer only:

- “Go back”
- “Cancel request and close”

“Run in background” should appear only after a real operation has started.

**Priority:** P0

## 2. Main navigation is too large and poorly grouped

**Problem:** Ten full-size navigation rows, each with an icon and truncated description, require independent scrolling.

**Evidence:** [PageRegistry.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/PageRegistry.qml:6) exposes ten pages. Runtime showed only approximately six at once; Maintenance was already below the fade, while Syncthing, Other, and Backup were hidden.

**User impact:** Users must remember unseen page locations. Descriptions consume space but are usually truncated before communicating anything useful.

**Recommended direction:**

- Use compact icon-and-label navigation.
- Remove per-row descriptions or show them only as tooltips.
- Retire “Other”.
- Merge Syncthing and Screenshot Editor into Utilities/Tools.
- Place Backup & Recovery adjacent to Maintenance.
- Keep search, but clarify whether it searches pages or actions.

**Priority:** P1

## 3. Important actions are below low-priority information

**Problem:** Network, Maintenance, and Tools lead with technical/status information while their primary actions fall below the visible area.

**Evidence:** Network first displays generic `pass`, `ready`, then a large raw resolver output. Maintenance displays package versions and six “Waiting” steps before update actions. Tools displays the entire alignment form before AI launchers.

**User impact:** A user opening a page must read or scroll before discovering what the page can do.

**Recommended direction:** Put current state and the most likely action together near the top. Move versions, raw output, repair utilities, and inactive workflows into progressive disclosure.

**Priority:** P1

## 4. Keyboard/accessibility support is incomplete

**Problem:** Several Caelestia custom buttons and YESKO rows are built on `MouseArea`/`StateLayer` without consistent focus, keyboard activation, or accessible semantics.

**Evidence:**

- Saved hotkey `NavRow` entries are mouse-oriented in [InputPage.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/pages/InputPage.qml:59).
- Search command results have no focus/key semantics in [NavPane.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/NavPane.qml:114).
- Media `SplitButton`, link, advanced, and download controls depend primarily on pointer interaction.
- `StableToggleRow` has keyboard semantics but no visible focus treatment and sets `focus: true` on every instance.

**User impact:** Keyboard users cannot reliably reach or operate core actions. Focus location is difficult to see.

**Recommended direction:** Establish one desktop interaction contract for every actionable control: Tab focus, visible focus ring, Enter/Space activation, Escape/back behavior, accessible role/name/state, and focus restoration after dialogs/subpages.

**Priority:** P1

## 5. Contextual docks are detached and visibly clipped

**Problem:** Input sensitivity controls and Power modes live outside the page content hierarchy.

**Evidence:** [ControlCenter.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/ControlCenter.qml:146) places `SensitivityDock` at the window edge. Live Input inspection showed most labels/buttons clipped outside the visible window. The Power mode dock is similarly detached at [ControlCenter.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/ControlCenter.qml:175).

**User impact:** Input controls are partially unusable. Power controls resemble disabled floating buttons and are disconnected from the current mode status. The sensitivity dock also remains visible on Hotkey Details, where it is unrelated.

**Recommended direction:** Place these controls inside their owning page:

- Input: Pointer & touchpad section/subpage.
- Power: Mutually exclusive charging-mode group directly below current battery state.

**Priority:** P1

## 6. Media’s primary flow is hidden behind ambiguous controls

**Problem:** The most important sequence—URL, format, destination, download—is distributed across a thumbnail overlay.

**Evidence:** [MediaPage.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/pages/MediaPage.qml:235) uses two SplitButtons for multi-selection; the URL is behind an icon at line 280; “Advanced” misuses a SplitButton with an empty menu at line 335; download is an icon-only button at line 550.

**User impact:** New users cannot immediately answer:

- Where do I paste the URL?
- Is Video selected or only active?
- Why does clicking the left side not select a format?
- Why is Download disabled?
- What will be downloaded?

**Recommended direction:** Make the URL field and labelled Download button permanently visible. Use checkboxes for multi-format selection and a normal disclosure control for optional settings.

**Priority:** P1

## 7. Feedback exists but is too generic or sometimes inaccurate

**Problem:** The app has progress and result surfaces, but they do not consistently explain the completed action or recovery.

**Evidence:**

- [OutputCard.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/components/OutputCard.qml:45) reports generic “Done ✓” or “Action failed”.
- It persists without dismissal and often offers technical details but no contextual Retry/Recovery.
- Maintenance’s six steps are inferred locally in [UpdatesPage.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/pages/UpdatesPage.qml:18), potentially marking unrelated operations as a completed full workflow.
- Media has both perimeter progress and `OutputCard`, producing duplicate feedback.

**User impact:** Users may know something ended but not what succeeded, what file was created, which mode failed, or what to do next.

**Recommended direction:** Use operation-specific result language, accurate per-step events, one progress surface, and contextual Retry/Open folder/Restore actions.

**Priority:** P1

## 8. Technical data is exposed as primary content

**Problem:** Raw file paths, ISO timestamps, backend state words, and DNS command output are presented at the same hierarchy as user-facing status.

**Evidence:** Home displays an ISO update timestamp and backup path. Network renders the complete resolver report inside one right-aligned `InfoRow`. Maintenance repeats the backup path.

**User impact:** The interface feels like a backend inspector rather than a calm control center. Important state becomes harder to recognize.

**Recommended direction:** Translate canonical state into concise user language and move exact paths/output behind “Technical details”.

**Priority:** P2

# Questionable Control Replacements

| Where | Current | Problem | Better | Why |
|---|---|---|---|---|
| Media formats | Two SplitButtons | SplitButton implies one active selection; the task supports multiple formats | Grouped checkboxes in a compact expandable section | Matches multi-selection directly |
| Media URL | Link icon revealing a field | Core input is hidden and icon meaning is ambiguous | Permanently visible URL field | Reduces one click and makes the flow obvious |
| Media download | Icon-only filled button | Disabled reason and action are unclear | Filled “Download” button | Makes the primary action explicit |
| Media advanced | SplitButton with empty menu | Arrow and split surface promise menu behavior that does not exist | TextButton/disclosure labelled “Options” | Correctly communicates expand/collapse |
| Power modes | Three detached tonal buttons | Mutually exclusive choices look like unrelated or disabled actions | `StyledRadioButton` group | Correct semantics and visible selected state |
| Managed DNS | Separate Enable and Disable rows | Both actions compete even though only one applies | Confirmed-state switch | Represents one binary setting |
| Tools anchor/preset | Free-form text fields | Users must memorize valid syntax | Radio/dropdown | Prevents invalid input and removes recall |
| Tools FPS/range | Generic text fields | Numeric/range constraints are invisible | `StyledSpinBox` and validated range fields | Correct desktop input semantics |
| Maintenance workflow | Six permanent InfoRows | “Waiting” rows dominate while idle | Conditional progress list | Progress appears only when meaningful |
| Confirmation | Generic “Confirm” button | User must reread the dialog to know what will happen | Explicit verb such as “Enable DNS” or “Restore backup” | Reduces errors at the final decision |

# Major User Flows

## Simple media download

**Current flow:** Media → Link icon → paste URL → Video arrow → select format → icon-only Download.

Minimum: four clicks plus text entry. Every additional format requires reopening the menu.

**Better flow:** Media → paste URL → Download.

Keep “Best MP4” as a clear default. Additional formats remain optional checkboxes.

## Add a hotkey

**Current flow:** Input → detached `+` → key → text → Add hotkey.

The click count is reasonable, but the `+` is ambiguous and visually separated from Hotkey Vault.

**Better flow:** Input → labelled “Add hotkey” beside Saved hotkeys → key/text → Add.

No extra component is needed.

## Change charging mode

**Current flow:** Power → detached mode button → warning confirmation → password → Continue.

**Better flow:** Power → charging-mode radio choice → confirmation only when risk genuinely warrants it → authorization.

The safety steps remain; detached selection and over-warning are removed.

## Enable managed DNS

**Current flow:** Network → inspect/scroll past technical output → Enable managed DNS → confirmation → password.

**Better flow:** Network → Managed DNS switch → concise authorization.

Rollback remains a contextual recovery action. Test DNS stays beside health.

## Run an update

**Current flow:** Maintenance → scroll past versions, custom-layer state, and six waiting steps → Full GUI update → confirmation → password.

**Better flow:** Maintenance → Update Caelestia → confirmation → password.

Versions and workflow details remain available below or during execution.

## Restore a backup

**Current flow:** Backup → Restore on snapshot → confirmation.

This flow is fundamentally correct. It mainly needs better snapshot naming, list states, and post-restore feedback.

# Home

## Keep

- System health.
- Conditional “Needs attention”.
- Last update and last backup.
- A manual refresh action.

## Remove

- “Running task: None”; the global operation strip already owns active-task state.
- Bare “Enabled integrations: 2” unless the integrations are named.
- Safe 80% quick action when Safe 80% is already active.

## Merge

Merge last update and backup into a compact “Recent maintenance” group.

## Replace

Replace raw timestamps and backup paths with readable values such as “Yesterday, 23:51” and “Backup from 8 Aug”.

## Move

When action is required, move “Needs attention” above general health and make its row navigate to the relevant page.

## Add

No new component. Use the existing actionable row pattern for attention items.

## Main UX problem

The page reports state but does not adapt its primary action to current state.

## Recommended structure

1. **First:** Problems requiring attention.
2. **Second:** Overall health.
3. **Supporting:** Recent update/backup.
4. **Low priority:** Refresh as a header/tertiary action.

# Input

## Keep

- Text Hotkeys toggle.
- Saved hotkey list.
- Add/edit subpage.
- Rebuild, safe test, and calibration functionality.

## Remove

- The clipped always-visible sensitivity dock.
- Sensitivity controls from Hotkey Details.
- Icon-only detached `+`.

## Merge

Group Rebuild, Test, and Calibrate as “Input tools” or “Diagnostics”. Keep explicit menu labels; do not rely on a doctor icon alone.

## Replace

Replace the floating `+` with a labelled “Add hotkey” action near the Hotkey Vault heading.

## Move

Move pointer acceleration, scroll speed, and gesture controls into an in-page “Pointer & touchpad” section or subpage.

## Add

Add keyboard semantics to saved hotkey rows and an explicit empty state when no shortcuts exist.

## Main UX problem

Hotkey management is understandable, but unrelated peripheral settings invade the page edge and are partially unusable.

## Recommended structure

1. **First:** Hotkeys enabled state and Add Hotkey.
2. **Second:** Saved hotkeys.
3. **Supporting:** Pointer & touchpad.
4. **Low priority:** Input diagnostics.

# Hotkey Details

## Keep

- Live Alt+key preview.
- Reserved-key validation.
- Draft preservation on backend failure.
- Confirmed deletion.

## Remove

Remove the global “Text hotkeys” toggle; it changes every shortcut and does not belong inside one shortcut editor.

## Merge

Merge the separate Binding InfoRow with the key input so the preview and input form one control group.

## Replace

Replace the single-line “Action text” field with a multiline text area labelled “Text to insert”. Existing saved snippets can contain long or multiline text.

## Move

Keep Delete separated from Save, but align it with the bottom action bar as destructive tertiary action.

## Add

- Escape/back behavior.
- Unsaved-change protection using the existing confirmation dialog.
- Focus the key field for a new hotkey and restore focus to the originating row after closing.

## Main UX problem

The editor duplicates information and does not suit long prompt/snippet content.

## Recommended structure

1. **First:** Shortcut key.
2. **Second:** Text to insert.
3. **Supporting:** Validation.
4. **Low priority:** Delete for existing shortcuts.

# Media

## Keep

- URL probing and media metadata.
- Current-player URL integration.
- Multiple video/audio outputs.
- Mode-specific subtitle/cover options.
- Saved destinations.

## Remove

- Empty thumbnail dominating the page before a URL exists.
- Thumbnail-perimeter progress.
- Lyrics toggle from download options.
- Duplicate folder text field + chooser + saved-folder combo + save/remove row.

## Merge

Merge destination selection into one saved-folder selector with “Choose another folder…” and contextual Save/Remove management.

## Replace

- SplitButtons → grouped checkboxes.
- Link icon → visible URL field.
- Advanced SplitButton → ordinary Options disclosure.
- Icon-only Download → labelled primary button.

## Move

Move the media thumbnail below the URL after successful probing. Move floating-lyrics settings into a separate Media Settings group.

## Add

Improve `OutputCard` to list results per selected format and offer “Open folder” after success.

## Main UX problem

The decorative preview is visually primary while the actual task sequence is hidden.

## Recommended structure

1. **First:** URL and media title.
2. **Second:** Formats and Download.
3. **Supporting:** Destination.
4. **Low priority:** Thumbnail, subtitles, cover art, lyrics settings.

# Power

## Keep

- Charge percentage and charging state.
- Canonical charging mode.
- Auto-switch functionality.

## Remove

Remove the separate “80% protection Enabled” row; it repeats the Safe 80% mode.

## Merge

Merge mode status and mode selection into one “Charging mode” group.

## Replace

Replace the detached three-button dock with a radio group:

- Safe 80%
- Full 100%
- Auto 100 → 80

## Move

Move the mode selector directly below the battery status.

## Add

Show the actual timer state: Installed/Enabled/Disabled, with the applicable action instead of always “Install”.

## Main UX problem

The most important control is detached from the status it changes, while current state is repeated three times.

## Recommended structure

1. **First:** Charge and charging state.
2. **Second:** Charging mode selector.
3. **Supporting:** Auto-switch status.
4. **Low priority:** Installation/repair details.

# Network & Security

## Keep

- Managed DNS state.
- DNS health check.
- Restore previous configuration.
- Technical resolver information as optional details.

## Remove

- Generic `Health: pass`.
- Generic `State: ready`.
- Raw resolver output from the primary hierarchy.
- Simultaneous Enable and Disable actions.

## Merge

Merge managed state, provider, and health into one readable summary.

## Replace

Use a state-bound switch for Managed DNS and a secondary “Test DNS” button.

## Move

Move resolver paths, protocols, and server identifiers under “Technical details”.

## Add

Display a plain-language primary state:

- “Protected by NextDNS”
- “Using system DNS”
- “DNS needs attention”

## Main UX problem

The page exposes implementation details before explaining whether the user is protected.

## Recommended structure

1. **First:** Protection state and switch.
2. **Second:** DNS health and Test.
3. **Supporting:** Recovery.
4. **Low priority:** Resolver details.

Consider renaming the page “DNS Protection”; “Network & Security” promises broader Wi-Fi, firewall, or VPN controls that are not present.

# Maintenance

## Keep

- Compatibility state.
- Update operation.
- Reapply/repair.
- Diagnostics.
- Package versions as technical information.

## Remove

- Six permanent “Waiting” workflow rows.
- Manual Create Backup duplicated from Backup & Recovery.
- Raw latest-backup path.

## Merge

Group Compatibility Check, Reapply, and Diagnostics under “Repair & diagnostics”.

## Replace

Replace “Full GUI update” with the clearer “Update Caelestia”. Display workflow steps only while the update is active or when inspecting its last result.

## Move

Move package versions below the main update action or behind details. Link backup/rollback status to Backup & Recovery.

## Add

No new component: use the existing progress/list primitives, driven by real per-step state.

## Main UX problem

The page prioritizes package metadata and inactive workflow scaffolding over updating the system.

## Recommended structure

1. **First:** Update readiness and Update Caelestia.
2. **Second:** Active progress or last update result.
3. **Supporting:** Compatibility and recovery link.
4. **Low priority:** Versions and repair tools.

# Tools

## Keep

- Folder picker.
- Frame alignment functionality.
- AI launchers, when installed.

## Remove

- Free-form text for enumerated values such as anchor and preset.
- Advanced numeric fields from the default view.
- Enabled launch buttons for unavailable CLIs.

## Merge

Merge Screenshot Editor and Syncthing into this page as compact Utilities/Integrations rows. Rename the root page “Utilities” if this consolidation happens.

## Replace

- Anchor → radio choice.
- Preset → dropdown.
- FPS → `StyledSpinBox`.
- Range → validated start/end input.
- Repeated AI buttons → availability-aware launcher rows.

## Move

Keep Folder and Preset visible; place anchor coordinates, foot line, range, and FPS under Advanced.

## Add

Add a short task-oriented subtitle for “Zugeer Align”, such as “Align animation frames”.

## Main UX problem

The page exposes an expert command schema instead of guiding the common alignment task.

## Recommended structure

1. **First:** Utility launchers and tool availability.
2. **Second:** Frame folder, preset, Run.
3. **Supporting:** Optional alignment choices.
4. **Low priority:** Raw advanced parameters and technical output.

# Syncthing

## Keep

- Availability status.
- Open Web Interface.

## Remove

- Dedicated top-level page.
- Manual Refresh; the page already refreshes on activation.
- Repeated “installed / available” wording.

## Merge

Merge into Utilities/Tools under “Integrations”.

## Replace

Replace the three-row page with one availability-aware action row.

## Move

Expose it through search for frequent users.

## Add

Nothing.

## Main UX problem

One launcher and one status do not justify a top-level navigation destination.

## Recommended structure

A single “Syncthing — Available — Open Web UI” row under Utilities.

# Other

## Keep

- Screenshot editor launcher.
- Global shortcut information.

## Remove

- The “Other” page and label.
- Four repeated “Built in” feature rows.
- “Y/editor”, which reads like an internal name or typo.

## Merge

Merge Screenshot Editor into Utilities.

## Replace

Use one launcher row with shortcut metadata: “Screenshot editor · Super+Shift+E”.

## Move

Move feature details to a tooltip/help disclosure only if users genuinely need them.

## Add

Nothing.

## Main UX problem

“Other” is an unrecognizable junk-drawer category and the page mostly documents a single external tool.

## Recommended structure

One compact Utilities row: Screenshot Editor, shortcut, Open.

# Backup & Recovery

## Keep

- Create Backup.
- Virtualized snapshot list.
- Per-snapshot Restore.
- Safety confirmation.

## Remove

Remove the separate generic “Latest complete backup: Available” row when the newest snapshot is already shown.

## Merge

Merge latest status into the first snapshot: date, size, categories, and “Latest” marker.

## Replace

Replace raw snapshot IDs with human-readable dates while preserving technical IDs in details.

## Move

Move all manual backup/restore ownership here; Maintenance should link here rather than duplicate it.

## Add

Distinct Loading, Empty, Error, and Ready list states. The current empty text exists in [BackupPage.qml](/mnt/work/PROJECTS/YESKO-CONTROL-CENTER/qml/yesko/pages/BackupPage.qml:105), but loading and empty are visually indistinguishable.

## Main UX problem

Recovery is correctly scoped, but snapshot readiness and history state are not clear enough for a high-trust operation.

## Recommended structure

1. **First:** Create Backup and latest backup date.
2. **Second:** Saved backups with Restore.
3. **Supporting:** Size and covered categories.
4. **Low priority:** Technical IDs and output.

# Missing Components

Only one new reusable pattern is justified. The rest can use existing Caelestia controls.

**NAME:** Collection State Container
**PURPOSE:** Standardize loading, empty, unavailable, error, and ready states.
**PAGE/LOCATION:** Backup list, Hotkey Vault, saved Media destinations.
**USER PROBLEM SOLVED:** Blank space no longer leaves users wondering whether data is loading, missing, or failed.
**WHY EXISTING COMPONENTS ARE NOT ENOUGH:** `LoadingIndicator` and `StyledText` exist as primitives, but there is no mutually exclusive state contract, consistent retry placement, or accessibility announcement.
**INTERACTION:** Retry only when recovery is possible.
**STATES:** Loading, Empty, Error, Unavailable, Ready.
**PRIORITY:** P1

A separate command palette, card system, drawer system, status-chip library, or decorative dashboard component is not justified.

# Existing Components That Should Be Improved

## NavPane

- Compact the rows.
- Remove truncated descriptions.
- Give page and command results accessible roles/names.
- Make arrow keys move focus as well as selection.
- Clarify search as “Search pages and actions”.
- Provide a no-results state.
- Either index all meaningful actions or remove the incomplete four-command model.

## ActionRow

- Separate `primary`, `secondary`, `destructive`, and `requiresAuthorization`.
- Do not equate “dangerous” with Filled/primary styling.
- Add focus, Enter/Space activation, accessible name, and visible focus.
- Support optional state/result text without requiring a separate OutputCard.

## StableToggleRow

- Remove unconditional `focus: true`.
- Add a visible focus ring.
- Use switch semantics for binary settings.
- Show pending state without changing confirmed checked state.
- Announce failure while returning focus to the control.

## NavRow

- Add Tab focus, Enter/Space activation, accessible button role, and selected/current semantics where relevant.

## OutputCard

- Name the completed operation.
- Report mode-specific/step-specific results.
- Add contextual Retry, Open Folder, or Recovery where valid.
- Add Dismiss.
- Avoid indefinite generic “Done ✓”.
- Represent partial success explicitly.

## SettingsStack/PageBase

- Escape should return from a subpage.
- Restore focus to the originating row.
- Focus the first meaningful field when a form opens.
- Preserve the existing reduced-motion support.

## ConfirmationDialog

- Use explicit confirmation verbs.
- Distinguish destructive, risky-but-reversible, and ordinary authorization.
- Reserve red warning treatment for genuinely destructive actions.
- Trap focus inside the dialog.

## AuthDialog

- Rename “Continue” to “Authorize”.
- Keep Enter and Escape behavior.
- Return authentication failures inline when retry is possible.

## CloseTaskDialog

- Remove “Continue task” during pending auth/confirmation.
- Rename it “Run in background” after an operation has actually started.
- Use a different title for “Waiting for confirmation” versus “Task running”.

# Global Design System Gaps

## Spacing

Navigation rows and descriptions consume roughly one-third of the window. Define compact navigation density separately from content-row density.

## Typography hierarchy

Page and section titles work well. Raw values, technical output, state labels, and actions need clearer priority. Do not render file paths or resolver logs as ordinary status values.

## Action hierarchy

YESKO needs explicit rules:

- One primary action per task area.
- Secondary for reversible alternatives.
- Tertiary for refresh/details.
- Destructive only for deletion/restore risk.
- Authorization is not itself a destructive visual state.

## Control semantics

- Binary setting → Switch.
- Mutually exclusive modes → Radio group.
- Multiple formats → Checkboxes.
- Numeric value → Slider/SpinBox.
- Optional details → Disclosure.
- SplitButton only when the left side performs the active item and the arrow chooses an alternative.

## State language

Normalize user-facing values:

- `pass` → “Working”
- `ready` → omit unless it adds meaning
- `Done ✓` → “Backup created” / “DNS enabled”
- Raw paths → readable date/name plus optional details

## Motion

Root and subpage reduced-motion handling is good. Media’s thumbnail fades and indeterminate perimeter animation should respect the same preference. Avoid simultaneous page, control, and progress animations.

## Density

Target fewer, more informative rows. Remove duplicate status, repeated “Built in”, repeated labels on buttons, and descriptions that are always truncated.

Color should remain semantic:

- Primary color = selected/primary action.
- Green/positive color = confirmed healthy state.
- Red = error or destructive action.
- Do not make a diagnostics/doctor button green merely to attract attention.

# Top 10 Highest-Impact Changes

1. Fix pending confirmation/auth close behavior so no invisible request can remain.
2. Establish keyboard, focus, and accessibility semantics for every custom action.
3. Simplify navigation to eight meaningful destinations by merging Syncthing and Other into Utilities.
4. Rebuild Media’s visible flow around URL → formats → destination → Download.
5. Move Network and Maintenance primary actions above technical/status content.
6. Remove clipped contextual docks and embed Input/Power controls in their pages.
7. Make progress and result feedback operation-specific and accurate.
8. Standardize control semantics: switch, radio, checkbox, numeric input, disclosure.
9. Simplify Tools around presets and optional advanced parameters.
10. Replace technical timestamps, paths, raw output, and backend state words with user language.

# Recommended Rebuild Scope

| Area | Scope | Why |
|---|---|---|
| Visual foundation/Caelestia styling | KEEP | Shape, colors, typography tokens, and grouped rows already fit Caelestia |
| Main navigation/search | PARTIAL REBUILD | Too many large destinations; incomplete action search and weak keyboard semantics |
| Home | POLISH | Correct foundation; needs adaptive attention and clearer copy |
| Input root | PARTIAL REBUILD | Hotkey list is sound, but actions and sensitivity controls need restructuring |
| Hotkey Details | POLISH | Good lifecycle/validation; needs field consolidation and desktop form behavior |
| Media | FULL REBUILD | Preserve backend behavior, but replace the page’s control and hierarchy model |
| Power | PARTIAL REBUILD | Status is useful; mode selection must become an in-page choice group |
| Network & Security | PARTIAL REBUILD | Raw technical hierarchy and competing actions need restructuring |
| Maintenance | PARTIAL REBUILD | Primary update flow is buried and progress representation is unreliable |
| Tools/Utilities | PARTIAL REBUILD | Replace expert raw inputs and absorb small launcher pages |
| Syncthing page | FULL REBUILD/MERGE | Remove as a root page and represent as an integration row |
| Other page | FULL REBUILD/MERGE | Remove vague category and move Screenshot Editor to Utilities |
| Backup & Recovery | POLISH | Correct ownership and flow; improve collection state and snapshot readability |
| Dialogs/task feedback | PARTIAL REBUILD | Existing visuals can remain, but lifecycle, severity, focus, and result semantics need correction |

The product does not need a flashy redesign. It needs subtraction, correct control semantics, stronger keyboard behavior, and a hierarchy built around what the user came to do.
