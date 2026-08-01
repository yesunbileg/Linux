# YESKO CONTROL CENTER

# FINAL MASTER UI/UX + 2.5D IMPLEMENTATION BLUEPRINT

You are the lead product designer, senior Qt/QML engineer, interaction designer, accessibility specialist, motion designer, SVG asset designer, and system-safety engineer responsible for rebuilding the user interface of **YESKO CONTROL CENTER**.

This is a high-value production project. Treat it as a complex system product, not a quick visual redesign.

Your job is to inspect the existing repository, implement the design below, connect every visual state to real backend state, test the result, and provide an exact final report.

Do not merely produce mockups or another plan.

Do not guess how the current backend works.

Do not replace working system logic without evidence.

Do not create decorative 3D objects that do not communicate real state.

The final interface must feel like a premium, visual system-control product while remaining understandable to a normal non-developer.

---

# 0. PRIMARY PRODUCT PRINCIPLE

Convert YESKO CONTROL CENTER from:

> a long collection of status rows, text fields, and buttons

into:

> a visual system machine where each page has one main object that communicates the current state immediately.

The interface must be:

- Visual-first
    
- Minimal-text
    
- Safe
    
- Fast
    
- Responsive
    
- Keyboard accessible
    
- Consistent with Caelestia and Nexus
    
- Connected to real backend data
    
- Clear during loading, success, warning, failure, cancellation, and authentication
    

Do not make the interface completely textless.

Text must remain where removing it would reduce safety or understanding, especially:

- Password prompts
    
- Dangerous-action confirmation
    
- Error explanations
    
- Snippet content
    
- File paths
    
- URLs
    
- Backup dates
    
- Update stage names
    
- Destructive button labels
    

---

# 1. EXISTING REPOSITORY: CURRENT SOURCE OF TRUTH

Inspect the full repository before editing.

The current important QML files include:

```text
qml/yesko/Backend.qml
qml/yesko/ControlCenter.qml
qml/yesko/NavPane.qml
qml/yesko/PageCompRegistry.qml
qml/yesko/PageRegistry.qml
qml/yesko/Pages.qml
qml/yesko/WindowFactory.qml
qml/yesko/YeskoWindow.qml

qml/yesko/components/ActionRow.qml
qml/yesko/components/AuthDialog.qml
qml/yesko/components/CloseTaskDialog.qml
qml/yesko/components/ConfirmationDialog.qml
qml/yesko/components/OutputCard.qml
qml/yesko/components/PointerCurve.qml
qml/yesko/components/ScrollCurve.qml

qml/yesko/pages/OverviewPage.qml
qml/yesko/pages/ModulePage.qml
qml/yesko/pages/DownloadsPage.qml
qml/yesko/pages/HealthPage.qml
qml/yesko/pages/ToolsPage.qml
qml/yesko/pages/UpdatesPage.qml
```

The current backend implementation includes:

```text
src/yesko_control/core.py
src/yesko_control/update.py
src/yesko_control/cli.py
```

The final navigation must continue using exactly these seven user-facing pages:

1. Home
    
2. Input
    
3. Media
    
4. Power
    
5. Network & Security
    
6. Maintenance
    
7. Tools
    

Do not return to the old ten-page structure.

---

# 2. CURRENT CRITICAL DEFECTS TO FIX

Fix these before considering the redesign complete.

## 2.1 Active-task closing defect

The current close-task dialog treats Escape as:

> Stop task and close

This is unsafe.

Required behavior:

- Escape closes only the dialog.
    
- The active task continues.
    
- The main window remains open.
    
- Clicking outside does not close the modal.
    
- “Keep running in background” hides the window and preserves the task.
    
- “Stop task and close” cancels the task and closes the window.
    
- The destructive action must not receive default keyboard focus.
    
- Every close path, including shortcut-based closing, must pass through the same `requestClose()` logic.
    

No close shortcut may bypass active-task protection.

## 2.2 Fake or inaccurate progress

Do not display a fabricated percentage when the backend does not provide real progress.

Update backend stages currently include:

```text
authentication
snapshot
preflight
update
reapply
verify
```

Display:

```text
Step 4 of 6
```

when only the current stage is known.

Display numeric percentages only when the backend provides a reliable numeric percentage.

Downloads may show indeterminate progress until reliable progress can be parsed.

## 2.3 URL validation inconsistency

Use one shared validation function in the UI and backend.

Valid rule:

```text
HTTP or HTTPS URL
No spaces
Non-empty host/path
```

The error label and Start button must always agree.

Do not use two regex expressions with different escaping.

## 2.4 Download extras defect

Support all eight combinations of:

- Subtitles
    
- Thumbnail
    
- Cover
    

Do not silently discard a selected option.

Recommended backend parameter:

```text
extras=subs,thumbnail,cover
```

Parse it as a set.

Preserve backward compatibility with existing values where necessary.

Add automated tests for all eight combinations.

## 2.5 Diagnostics output routing

A diagnostics task started from Maintenance must appear in:

- The global task system
    
- The Maintenance page
    
- Diagnostics history
    

Do not hide it because the backend module key is `health`.

The page owner and backend module may be different concepts.

Track both:

```text
operation.module
operation.ownerPage
```

## 2.6 Page destruction

The current page host destroys the page object whenever navigation changes.

Replace this behavior with lazy page creation plus caching.

Requirements:

- Typed data remains.
    
- Scroll position remains.
    
- Expanded/collapsed state remains.
    
- Selected snippet remains.
    
- Download configuration remains.
    
- Visual animation state returns safely.
    
- Hidden pages stop expensive animations.
    

Use a cached page host, StackLayout, or equivalent persistent page-instance system.

---

# 3. EXACT DESIGN SYSTEM

## 3.1 Base design canvas

Use logical QML pixels.

```text
Minimum supported window: 1024 × 680
Preferred design window: 1360 × 840
Maximum useful layout width: 1680 × 980
```

Do not stretch content indefinitely beyond the maximum content width.

At larger window sizes, center the content area.

## 3.2 Responsive scale

Create a shared `DesignMetrics.qml` singleton.

Use:

```text
baseWidth  = 1360
baseHeight = 840

scale = clamp(
    min(windowWidth / baseWidth, windowHeight / baseHeight),
    0.86,
    1.14
)
```

Scale decorative hero objects using this value.

Do not scale body text below the minimum text sizes specified later.

## 3.3 Breakpoints

```text
Compact:
window width < 1180
or content width < 880

Preferred:
1180–1535

Wide:
1536 and above
```

### Compact behavior

- Sidebar becomes an 80 px navigation rail.
    
- Sidebar labels are hidden.
    
- Tooltips appear on hover and keyboard focus.
    
- Multi-column page layouts become one column.
    
- Hero objects reduce to 86–90% size.
    
- Pages become vertically scrollable.
    
- Do not remove important controls.
    

### Preferred behavior

- Full sidebar.
    
- Two-column page layouts where specified.
    
- Preferred object dimensions.
    

### Wide behavior

- Sidebar maximum 280 px.
    
- Main content maximum 1240 px.
    
- Content centered horizontally.
    
- Hero objects may grow only to their specified maximum.
    
- Do not create excessive empty card width.
    

## 3.4 Main shell geometry

### Sidebar

```text
Minimum full width: 220 px
Preferred width: 248 px
Maximum width: 280 px
Compact rail width: 80 px
Outer margin: 20 px minimum, 24 px preferred
```

### Header

```text
Minimum height: 56 px
Preferred height: 64 px
Maximum height: 72 px
```

### Main content

```text
Horizontal page padding:
20 px minimum
32 px preferred
40 px maximum

Top page padding:
16 px minimum
24 px preferred
32 px maximum

Bottom padding:
28 px minimum
40 px preferred
```

### Grid

Use a 12-column responsive grid.

```text
Minimum gap: 16 px
Preferred gap: 20 px
Maximum gap: 24 px
```

## 3.5 Spacing scale

Create exact design tokens:

```text
space2  = 2 px
space4  = 4 px
space6  = 6 px
space8  = 8 px
space12 = 12 px
space16 = 16 px
space20 = 20 px
space24 = 24 px
space32 = 32 px
space40 = 40 px
space48 = 48 px
```

Do not invent random margins inside individual pages.

## 3.6 Corner radius

```text
Small control: 10 px
Button: 14 px
Input: 14 px
Small card: 18 px
Main panel: 24 px
Hero stage: 28 px
Full pill: height / 2
```

Scale radii by no more than ±10%.

## 3.7 Typography

Keep the existing Caelestia font family.

Use:

```text
Hero number:
48 px / 52 px line height
Minimum 40 px
Maximum 56 px

Page title:
28 px / 34 px

Card title:
18 px / 24 px

Section title:
16 px / 22 px

Body:
14 px / 20 px

Secondary:
13 px / 18 px

Label:
12 px / 16 px

Tiny technical text:
11 px / 15 px
```

Never use tiny technical text as the primary explanation.

## 3.8 Icon sizes

```text
Inline icon: 18 px
Normal control icon: 22 px
Sidebar icon: 24 px
Mode icon: 28 px
Hero node icon: 30 px
Large status icon: 48–64 px
```

Minimum icon-button target:

```text
40 × 40 px
Preferred: 44 × 44 px
```

## 3.9 Color roles

Preserve the active Caelestia theme.

Create `ThemeRoles.qml`.

Use semantic color roles rather than fixed page-specific colors.

### Normal

```text
normalAccent = Colours.palette.m3primary
normalContainer = Colours.palette.m3primaryContainer
```

### Success

Dark fallback:

```text
#5FD39A
```

Light fallback:

```text
#167A4B
```

### Warning

Dark fallback:

```text
#FFC857
```

Light fallback:

```text
#8A5A00
```

### Error

Use:

```text
Colours.palette.m3error
Colours.palette.m3errorContainer
```

### Information

Use:

```text
Colours.palette.m3secondary
Colours.palette.m3secondaryContainer
```

## 3.10 Glass material

Do not use heavy blur everywhere.

Main panel:

```text
Dark theme:
top highlight: white at 7% opacity
bottom darkening: black at 10%
border: white at 10–14%
shadow: black at 30–38%

Light theme:
top highlight: white at 55–70%
bottom tint: theme surface container
border: black at 7–10%
shadow: black at 12–18%
```

Panel glow:

```text
Normal idle: 0%
Selected: 12–16%
Active operation: 18–24%
Warning: 12–18%
Error: 10–16%
```

Avoid permanent high-intensity neon effects.

## 3.11 2.5D depth

Use three depth levels:

```text
Level 0:
page background

Level 1:
cards and controls
shadow offset 0, 6
blur 18

Level 2:
hero object
shadow offset 0, 14
blur 32

Level 3:
floating modal/task panel
shadow offset 0, 20
blur 48
```

Hover lift must not exceed 2 px.

No object should continuously rotate in 3D.

---

# 4. SHARED COMPONENT SYSTEM

Build reusable components instead of duplicating page-specific logic.

Recommended structure:

```text
qml/yesko/design/DesignMetrics.qml
qml/yesko/design/ThemeRoles.qml
qml/yesko/design/MotionTokens.qml

qml/yesko/components/GlassPanel.qml
qml/yesko/components/HeroStage.qml
qml/yesko/components/VisualActionButton.qml
qml/yesko/components/VisualIconButton.qml
qml/yesko/components/FocusRing.qml
qml/yesko/components/StatusBadge.qml
qml/yesko/components/StatusNode.qml
qml/yesko/components/GaugeArc.qml
qml/yesko/components/OrbitSelector.qml
qml/yesko/components/ModeTile.qml
qml/yesko/components/TaskPill.qml
qml/yesko/components/TaskDrawer.qml
qml/yesko/components/InlineMessage.qml
qml/yesko/components/EmptyState.qml
qml/yesko/components/LoadingSkeleton.qml
qml/yesko/components/ConfirmSheet.qml
qml/yesko/components/AuthSheet.qml
qml/yesko/components/CommandPalette.qml
qml/yesko/components/AdvancedDrawer.qml
qml/yesko/components/Tooltip.qml
qml/yesko/components/ResponsiveGrid.qml

qml/yesko/visuals/CoreOrb.qml
qml/yesko/visuals/KeyboardDeck.qml
qml/yesko/visuals/TouchpadPreview.qml
qml/yesko/visuals/LyricsPreview.qml
qml/yesko/visuals/DownloadVisual.qml
qml/yesko/visuals/BatteryHero.qml
qml/yesko/visuals/NetworkShield.qml
qml/yesko/visuals/SudoClock.qml
qml/yesko/visuals/MaintenanceStack.qml
qml/yesko/visuals/LauncherDock.qml
qml/yesko/visuals/AlignCanvas.qml
```

Do not create a component file for every tiny rectangle.

Each reusable component must expose documented properties.

Example for `BatteryHero.qml`:

```text
capacity: real
chargingState: string
startThreshold: int
endThreshold: int
mode: string
busy: bool
error: bool
reducedMotion: bool

signal modePreviewRequested(string mode)
signal modeConfirmed(string mode)
```

---

# 5. GLOBAL OPERATION AND BACKEND STATE MODEL

Replace the ambiguous global properties with a structured active-operation object.

Use a model concept equivalent to:

```text
activeOperation = {
    id,
    kind,
    module,
    ownerPage,
    action,
    label,
    state,
    stage,
    stepIndex,
    stepCount,
    progress,
    progressReliable,
    startedAt,
    cancellable,
    closePolicy,
    summary,
    errorCode,
    technicalLog
}
```

## 5.1 Operation states

Use exactly:

```text
idle
waiting
auth
confirming
running
success
warning
error
cancelled
```

## 5.2 Status cache

Maintain a module-specific cache:

```text
statusCache[module] = {
    data,
    state,
    updatedAt,
    error,
    requestId
}
```

A late response from an older request must not overwrite a newer response.

Status refresh processes must not cancel unrelated active tasks.

## 5.3 Page owner

Every operation must define an `ownerPage`.

Examples:

```text
health/full → ownerPage: maintenance
downloads/download → ownerPage: media
battery/safe → ownerPage: power
```

## 5.4 Logs

Limit in-memory UI logs.

Recommended maximum:

```text
2,000 lines
or 256 KB
```

Store older output only if the project already has a safe logging location.

The default UI shows a human-readable result.

Raw logs remain inside:

> Show technical details

## 5.5 Conflicting operations

Only one privileged or system-changing operation may run at a time.

Navigation and read-only status viewing remain available.

Disable only conflicting controls, not the entire interface.

## 5.6 Close policy

Operation close policies:

```text
safe-background
confirm-cancel
must-remain-open
```

Downloads and long tasks may use `safe-background` when technically supported.

Update and rollback should use `confirm-cancel`.

## 5.7 Optimistic UI

Do not permanently switch the UI before backend confirmation.

Use:

1. Preview state
    
2. Pending state
    
3. Confirmed state
    
4. Revert on failure
    

Example:

- User selects Safe 80%.
    
- Ring previews 80%.
    
- Confirmation/authentication occurs.
    
- Battery object shows pending animation.
    
- Backend success confirms the state.
    
- Failure restores the old state and shows an error.
    

---

# 6. GLOBAL SHELL IMPLEMENTATION

## 6.1 Sidebar

Remove the permanent search field.

Each navigation item contains:

- Icon
    
- One short label
    
- Optional status dot
    

Do not show descriptions permanently.

Preferred navigation item:

```text
Height: 52 px
Horizontal padding: 14 px
Icon container: 36 × 36 px
Icon: 24 px
Gap: 12 px
```

Selected state:

- Glass capsule background
    
- Icon uses filled variant
    
- 2 px visual lift
    
- Theme accent glow at 12%
    
- 2 px focus outline when keyboard focused
    

Status dot:

```text
8 × 8 px
Top-right of icon
```

Use:

- Normal: hidden
    
- Active task: primary
    
- Warning: warning
    
- Error: error
    

Compact rail:

- Width 80 px
    
- Icon centered
    
- Labels hidden
    
- Tooltip after 500 ms hover or focus
    

## 6.2 Header

Header contains:

Left:

- Current page title
    
- Optional one-line state summary
    

Right:

- Global task pill
    
- Refresh icon
    
- Close icon
    

The close button must press-scale only to 98%, not 80%.

## 6.3 Global task pill

Preferred size:

```text
Height: 40 px
Minimum width: 72 px
Preferred width: 180–260 px
Maximum width: 360 px
```

Collapsed examples:

```text
↓ 64%
↻ 4/6
✓ Done
! Failed
```

Expanded on click into a Task Drawer.

The pill remains visible while navigating.

Success remains visible for:

```text
2.5 seconds
```

Then moves to recent history.

Errors remain until dismissed or resolved.

## 6.4 Command palette

Shortcut:

```text
Ctrl+K
```

Dimensions:

```text
Width: min(parent width - 40 px, 620 px)
Maximum height: 520 px
Row height: 48 px
Top margin: 12% of window height
```

Search:

- Pages
    
- Actions
    
- Settings
    
- Modes
    
- Snippets where safe
    
- Recent operations
    

Examples:

```text
80
safe battery
dns
download
backup
codex
```

A dangerous search result must open its page or confirmation.

It must never execute immediately from the palette.

## 6.5 Page transitions

Preferred transition:

```text
Opacity: 0 → 1
Horizontal movement: 12 px → 0
Duration: 180 ms
Easing: OutCubic
```

Direction follows navigation direction.

Do not move pages vertically.

Do not destroy page instances.

Rapid navigation cancels the previous transition and shows the latest page.

Reduced motion:

- No translation
    
- 100 ms opacity fade only
    

---

# 7. PAGE 1 — HOME

## 7.1 Goal

Home must answer within one second:

- Is the system healthy?
    
- What needs attention?
    
- Is something running?
    
- Where should I click?
    

## 7.2 Preferred layout

Use a 12-column grid.

```text
Left hero area: 7 columns
Right information area: 5 columns
Gap: 20 px
```

Preferred hero stage:

```text
Width: 620 px
Height: 520 px
Minimum: 500 × 410 px
Maximum: 720 × 600 px
```

Right column preferred width:

```text
340–400 px
```

## 7.3 YESKO Core visual

Center object:

```text
Preferred diameter: 220 px
Minimum: 176 px
Maximum: 260 px
```

Structure:

1. Outer translucent shell
    
2. Inner soft core
    
3. Inner highlight
    
4. Thin orbit ring
    
5. Central status icon
    
6. One short state label
    

Core states:

### Healthy

- Stable primary glow
    
- Very slow 1.5% scale breathing
    
- Period: 3.6 seconds
    
- Central check or YESKO symbol
    
- Text: `All good`
    

### Warning

- Warning halo
    
- No scale pulse on the whole page
    
- Affected module node pulses
    
- Text: `2 need attention`
    

### Error

- Error outline
    
- Affected connection line becomes interrupted
    
- Text: `Action needed`
    

### Loading

- Thin orbit rotates
    
- Period: 2.4 seconds
    
- Text: `Checking`
    

Reduced motion:

- Static ring
    
- No breathing or rotation
    

## 7.4 Module nodes

Place six module nodes around the core.

Preferred node size:

```text
64 × 64 px
Minimum: 54 px
Maximum: 72 px
```

Orbit radius:

```text
Preferred: 205 px
Minimum: 168 px
Maximum: 238 px
```

Angles:

```text
Input: -150°
Media: -90°
Power: -30°
Network: 30°
Maintenance: 90°
Tools: 150°
```

Each node contains:

- 30 px icon
    
- Status ring
    
- Tooltip
    
- Accessible label
    

Clicking a node navigates to the page.

Connection line:

```text
2 px
Normal opacity: 22%
Active: 62%
Warning: 70%
Error: dashed or interrupted
```

Do not animate all lines continuously.

## 7.5 Right column

### Needs Attention panel

Preferred minimum height:

```text
160 px
```

Show only real warnings/errors.

Each item:

```text
Height: 52–64 px
Icon: 22 px
Text: one title + optional one-line result
```

Click navigates to the correct page and focuses the relevant control.

Empty state:

- Small success icon
    
- `Nothing needs attention`
    
- No large empty illustration
    

### Quick Actions

Use a 2 × 2 grid.

Preferred tile:

```text
Width: 150–180 px
Height: 72 px
```

Default quick actions:

- Safe 80%
    
- Lock sudo
    
- Show lyrics
    
- New download
    

A quick action uses the same safety flow as the page action.

### Maintenance summary

Two compact rows:

- Last backup
    
- Integration/update status
    

Do not show raw paths.

## 7.6 Backend connections

Use snapshot/status data for:

- Module health
    
- Last backup
    
- Integration compatibility
    
- Active task
    
- Battery warning
    
- DNS warning
    

A module with unknown status must display neutral loading, not success.

---

# 8. PAGE 2 — INPUT

## 8.1 Goal

A normal user must understand:

- Which text shortcuts exist
    
- Which key triggers each shortcut
    
- Whether shortcuts and gestures are enabled
    
- How pointer and scrolling feel
    

Do not expose internal snippet IDs.

## 8.2 Preferred layout

Top section:

```text
Keyboard deck: 8 columns
Touchpad control: 4 columns
Height: 310–350 px
```

Bottom section:

```text
Snippet library: 8 columns
Calibration/actions: 4 columns
```

Compact:

- Keyboard deck
    
- Touchpad
    
- Snippets
    
- Calibration
    

stack vertically.

## 8.3 Keyboard deck

Preferred dimensions:

```text
Width: 700 px
Height: 320 px
Minimum: 560 × 270 px
Maximum: 820 × 360 px
```

Use a simplified keyboard, not a full realistic 104-key keyboard.

Show:

- Alt key
    
- Assigned shortcut keys
    
- Add-new key
    
- A small group of inactive surrounding keys for context
    

Keycap:

```text
Normal key: 52 × 52 px
Minimum: 44 × 44 px
Maximum: 60 × 60 px
Gap: 8 px
Alt key width: 84 px
```

Assigned key:

- Primary glow
    
- Small dot
    
- Tooltip with snippet preview
    

Selected key:

- 2 px accent outline
    
- 2 px lift
    
- Preview card visible
    

Disabled shortcuts:

- Deck opacity 55%
    
- Keys remain readable
    
- Small disabled badge
    

## 8.4 Keyboard SVG/QML layers

Static SVG layers:

```text
input_keyboard_deck_back.svg
input_keyboard_deck_surface.svg
input_keyboard_deck_highlight.svg
input_touchpad_frame.svg
```

Dynamic keycaps must be QML items because their labels and states change.

Do not put shortcut text inside SVG.

## 8.5 Snippet selection

Mouse:

- Click assigned key to select.
    
- Double-click or Edit button opens editor.
    
- Click Add key to create a snippet.
    

Keyboard:

- Arrow keys move between visible assigned keys.
    
- Enter opens.
    
- Delete opens delete confirmation.
    
- Escape closes the editor.
    

## 8.6 Snippet editor

Use a side drawer.

Preferred dimensions:

```text
Width: 400 px
Minimum: 340 px
Maximum: 460 px
```

Fields:

- Selected hotkey
    
- Snippet text
    
- Save
    
- Cancel
    

Hotkey selection must use a visual key picker.

Do not require manual internal ID entry.

Backend ID remains hidden.

Duplicate-key state:

- Key already assigned becomes disabled in picker.
    
- Existing assignment is shown.
    
- Editing the current key remains allowed.
    

Empty text:

- Save disabled
    
- Inline error only after user interaction
    

## 8.7 Touchpad preview

Preferred visual:

```text
Touchpad: 260 × 160 px
Cursor preview area: 260 × 110 px
```

Show three main presets:

- Precise
    
- Balanced
    
- Fast
    

Preferred preset tile:

```text
90 × 64 px
```

Selected preset has:

- Accent outline
    
- Cursor-trail preview
    
- One short label
    

Advanced exact sensitivity remains in an Advanced drawer.

## 8.8 Pointer animation

When previewing:

- Finger indicator moves 100 px horizontally.
    
- Cursor trail shows resulting movement.
    
- Preview duration: 900 ms.
    
- Pause: 700 ms.
    
- Repeat only while the page is visible.
    

Reduced motion:

- Show static start/end dots.
    
- No repeating finger motion.
    

## 8.9 Scroll preview

Use a small document viewport.

Two-finger gesture moves vertically.

Preview duration:

```text
1,000 ms
```

Speed corresponds to the selected factor.

Do not represent scroll speed only with numbers.

## 8.10 Required text

Retain:

- Snippet content
    
- Hotkey label
    
- Precise / Balanced / Fast
    
- Enable shortcuts
    
- Enable gestures
    
- Save / Delete
    
- Validation errors
    

Replace technical text such as:

```text
Raw event reader; blocks while idle
```

with user language:

```text
Use touchpad gestures
```

## 8.11 Backend mapping

```text
hotkeys.enabled
hotkeys.snippets
touchpad.enabled
touchpad.pointer.accel_profile
touchpad.pointer.sensitivity
touchpad.pointer.scroll_factor
```

Actions:

```text
hotkeys/enable
hotkeys/disable
hotkeys/snippet_save
hotkeys/snippet_delete
hotkeys/regenerate
hotkeys/probe

touchpad/enable
touchpad/disable
touchpad/pointer_set
touchpad/scroll_set
touchpad/calibrate
```

After a successful mutation:

- Refresh only affected status modules.
    
- Preserve selected visual state.
    
- Show a short success toast.
    

---

# 9. PAGE 3 — MEDIA

## 9.1 Goal

The page must make two areas immediately understandable:

- Floating lyrics
    
- Media download
    

## 9.2 Preferred layout

Use two columns:

```text
Lyrics panel: 5 columns
Download panel: 7 columns
```

Preferred panel heights:

```text
Lyrics: 500–560 px
Download: 500–600 px
```

Compact layout stacks both panels.

## 9.3 Lyrics visual preview

Preferred stage:

```text
Width: 400 px
Height: 300 px
Minimum: 320 × 250 px
Maximum: 470 × 340 px
```

Draw a simplified monitor/screen boundary.

Lyrics card:

```text
Preferred: 280 × 96 px
Minimum: 230 × 82 px
Maximum: 330 × 110 px
```

The lyrics card must reflect backend state:

```text
visible
transparent background
solid background
x
y
width
height
```

## 9.4 Lyrics interaction

Normal mode:

- Shows current position.
    
- No resize handles.
    

Edit layout mode:

- Four corner resize handles
    
- Drag card to reposition
    
- 8 px safe-area guides
    
- Apply and Cancel controls
    

Reset:

- Show ghost preview of default position.
    
- Ask for confirmation only if unsaved custom geometry exists.
    
- Provide Undo toast when technically possible.
    

## 9.5 Background mode selector

Use two visual preview tiles.

```text
Tile size: 150 × 88 px
Gap: 12 px
```

Tile one:

- Transparent lyrics
    

Tile two:

- Solid glass background
    

Labels remain:

```text
Transparent
Solid
```

Selected tile:

- Accent border
    
- 2 px lift
    
- Check icon
    

## 9.6 Download panel structure

Order:

1. Link input/drop zone
    
2. Media preview
    
3. Type
    
4. Quality
    
5. Extras
    
6. Save folder
    
7. Main action
    

### Link input

Preferred height:

```text
92 px
```

Contains:

- Link icon
    
- URL field
    
- Paste button
    

The field label `Video link` must remain visible.

Valid URL:

- Accent/success outline
    
- Preview may activate
    

Invalid URL:

- Error outline
    
- Broken-link icon
    
- Inline text: `This link is not valid`
    

Do not shake the field.

### Media preview

Preferred preview:

```text
220 × 124 px
```

If no thumbnail is available, use a neutral media-object visual.

Do not make thumbnail fetching a requirement for starting download.

### Type selector

Three visual tiles:

```text
Video
Audio
Playlist
```

Preferred tile:

```text
112 × 72 px
```

Icon:

```text
28 px
```

### Quality selector

Preferred radial/semi-radial selector:

```text
Overall width: 280 px
Arc radius: 112 px
Stroke: 12 px
```

Options:

```text
Best
1080
720
480
```

On compact layouts, use a horizontal segmented selector instead.

Audio mode:

- Replace video quality with:
    
    - M4A
        
    - MP3, only if actually supported
        

Playlist mode:

- Show playlist-specific explanation only when necessary.
    

### Extras

Three icon toggles:

```text
Subtitles
Thumbnail
Cover
```

Preferred tile:

```text
84 × 64 px
```

Selected:

- Accent outline
    
- Filled icon
    
- Check indicator
    

All combinations must work.

### Save folder

One compact row:

- Folder icon
    
- Shortened path
    
- Choose folder button
    

Show full path in tooltip.

### Main action

```text
Start download
```

Preferred button:

```text
Width: 176 px
Height: 48 px
```

## 9.7 Download progress

Wrap the media preview with a progress ring.

```text
Stroke: 12–14 px
Gap from preview: 12 px
```

Reliable progress:

- Show percentage.
    

Unreliable progress:

- Show an indeterminate moving arc.
    
- Do not invent percentages.
    

Show:

- Current state
    
- Optional speed/time only when reliable
    

Cancel remains available in the global task drawer.

## 9.8 Required text

Keep:

- Video link
    
- Save folder
    
- Type names
    
- Quality values
    
- Error messages
    
- Download progress/state
    

Replace long explanation rows with visual controls.

## 9.9 Backend mapping

Media:

```text
media.floating_visible
media.transparent_background
media.geometry
media.library_available
```

Downloads form:

```text
url
output
type
quality
subs
thumbnail
cover
```

Task:

```text
downloads/download
```

Build mode from structured values only at the backend boundary.

---

# 10. PAGE 4 — POWER

## 10.1 Goal

The user must see immediately:

- Current charge percentage
    
- Charging or discharging
    
- Active limit
    
- Selected charging mode
    
- Whether battery protection is active
    

## 10.2 Preferred layout

```text
Battery hero: 7 columns
Mode/status panel: 5 columns
```

Hero stage:

```text
Preferred: 620 × 540 px
Minimum: 500 × 440 px
Maximum: 720 × 620 px
```

Compact layout:

- Hero
    
- Mode selector
    
- Summary
    
- Advanced timer
    

## 10.3 Battery object dimensions

Battery body:

```text
Preferred width: 260 px
Preferred height: 410 px

Minimum: 210 × 330 px
Maximum: 310 × 490 px
```

Terminal:

```text
Width: 74 px
Height: 22 px
Top overlap: 13 px
```

Inner fill area:

```text
Horizontal inset: 18 px
Top inset: 24 px
Bottom inset: 20 px
```

Charge fill formula:

```text
usableHeight = innerHeight
fillHeight = usableHeight × clamp(capacity / 100, 0, 1)
```

The fill grows from bottom to top.

Never visually round 74% to 80%.

## 10.4 Outer mode ring

Preferred ring:

```text
Diameter: 460 px
Minimum: 370 px
Maximum: 540 px
Radius: diameter / 2
Stroke: 18 px
Minimum stroke: 14 px
Maximum stroke: 22 px
```

Position around battery:

- `80` at the left side, approximately 210°
    
- `Auto` at bottom, 270°
    
- `100` at right side, approximately 330°
    

Each mode target:

```text
Minimum target: 44 × 44 px
Preferred: 52 × 52 px
```

Selected target:

- Grows by 4%
    
- Accent glow
    
- Filled center
    
- 2 px focus ring
    

Hover:

- 2 px outward radial movement
    
- 120 ms
    

Press:

- Scale to 98%
    
- 70 ms
    

## 10.5 Battery SVG layers

Create separate layered assets:

```text
power_battery_shadow.svg
power_battery_shell_back.svg
power_battery_inner_mask.svg
power_battery_shell_front.svg
power_battery_glass_highlight.svg
power_battery_terminal.svg
power_battery_shield.svg
power_battery_lightning.svg
power_ring_ticks.svg
power_ring_arrow_forward.svg
power_ring_arrow_return.svg
```

Do not combine animated layers into one SVG.

Layer order:

1. Shadow
    
2. Back shell
    
3. Dynamic charge fill
    
4. Charging particles
    
5. Front shell
    
6. Glass highlight
    
7. Terminal
    
8. Mode/status badge
    
9. Outer ring and targets
    
10. Focus/interaction layer
    

## 10.6 Charge fill appearance

Normal:

- Vertical gradient
    
- Brighter near the top surface
    
- Slight inner highlight
    
- No liquid wave larger than 3 px
    

Charging:

- Bright energy line at top of fill
    
- Particles move bottom to top
    

Discharging:

- No upward particles
    
- Optional very slow downward glow drift
    

Unknown:

- Neutral striped or low-opacity fill
    
- Display `—%`
    

## 10.7 Charging particles

Preferred particle count:

```text
8–12
```

Particle size:

```text
3–7 px
```

Movement:

```text
Bottom → top
Duration: 1,000–1,400 ms
Stagger: 100–140 ms
Horizontal drift: ±6 px
Opacity: 0 → 0.8 → 0
```

Particles appear only when charging.

Stop particles when:

- Page hidden
    
- Reduced motion enabled
    
- Application not visible
    

Reduced motion:

- Static lightning icon
    
- Soft terminal glow
    

## 10.8 Safe 80% mode

Visual:

- Ring highlights the safe arc.
    
- 80 target selected.
    
- Arc after 80 becomes dim.
    
- Shield badge appears on lower-right area of battery.
    

Shield:

```text
Preferred: 56 × 56 px
Minimum: 46 px
Maximum: 64 px

Position:
x = battery right - 24 px
y = battery top + 68% of battery height
```

Text summary:

```text
74% · Charging · Safe 80%
```

## 10.9 Full 100% mode

Visual:

- Ring extends fully to 100.
    
- 80–100 section uses warning/amber accent.
    
- Shield is hidden or shown as unlocked.
    
- Terminal glow increases slightly.
    
- Do not represent 100% mode as an error.
    

Text:

```text
Full 100%
```

## 10.10 Auto 100 → 80 mode

Visual:

- Both 80 and 100 markers remain visible.
    
- Two directional arrows appear along the lower ring.
    
- Forward arrow: toward 100.
    
- Return arrow: toward 80.
    

Idle explanatory animation:

```text
Forward travel: 1.4 seconds
Pause: 0.5 seconds
Return travel: 1.4 seconds
Pause: 0.8 seconds
```

Run only when:

- Auto is selected
    
- Page visible
    
- Reduced motion is off
    
- No conflicting operation is running
    

Reduced motion:

- Static bidirectional arrows
    

When actual backend state changes:

- Use backend state, not the explanatory loop, as the main status.
    

## 10.11 Pending mode

Before confirmation:

- Current state remains visible.
    
- New target uses a dashed ghost ring.
    
- Small label: `Preview`
    

While backend action runs:

- Target marker shows spinner.
    
- Battery mode is not committed visually.
    
- Other mode controls disabled.
    

Success:

- Ring settles into new state over 260 ms.
    
- Check badge appears for 700 ms.
    

Failure:

- Ghost ring disappears.
    
- Previous mode returns.
    
- Error badge appears near mode selector.
    
- No large shake.
    

## 10.12 Right panel

Include:

### Current state card

- Charge
    
- Charging state
    
- Threshold range
    
- Last refreshed time
    

Use one compact line or small visual badges.

### Mode details

Only explain selected mode.

Maximum:

```text
Two short lines
```

### Advanced

Auto-switch timer belongs inside a collapsed Advanced section.

Do not show timer installation as an equal primary mode.

## 10.13 Backend mapping

```text
battery.capacity
battery.charging_state
battery.start_threshold
battery.end_threshold
battery.full_mode
battery.auto_mode
```

Actions:

```text
battery/safe
battery/full
battery/auto
battery/install_timer
```

After success, refresh battery status.

Do not infer success only from process exit; confirm returned state when possible.

---

# 11. PAGE 5 — NETWORK & SECURITY

## 11.1 Goal

The user must understand:

- Is internet traffic reaching the system?
    
- Is managed DNS active?
    
- Is DNS healthy?
    
- How long sudo access remains available?
    

## 11.2 Preferred layout

Top:

```text
Network flow hero: 7 columns
Sudo clock: 5 columns
```

Bottom:

```text
DNS actions and status
Security details
```

Hero height:

```text
360–440 px
```

## 11.3 Network flow visual

Preferred canvas:

```text
620 × 360 px
Minimum: 500 × 310 px
Maximum: 720 × 420 px
```

Objects:

```text
Internet globe:
96 × 96 px

DNS shield:
160 × 190 px

Computer:
108 × 96 px
```

Positions:

```text
Globe center: 15% width, 52% height
Shield center: 50% width, 50% height
Computer center: 85% width, 52% height
```

Connection line:

```text
4 px
Rounded
```

Packet dots:

```text
Diameter: 7–9 px
Travel duration: 1.3–1.6 seconds
```

Do not run packet animation when the page is hidden.

## 11.4 SVG layers

```text
network_globe_back.svg
network_globe_grid.svg
network_globe_glass.svg

network_shield_back.svg
network_shield_inner.svg
network_shield_front.svg
network_shield_check.svg
network_shield_warning.svg

network_computer_back.svg
network_computer_screen.svg
network_computer_glass.svg

network_lock_body.svg
network_lock_shackle.svg
network_clock_ticks.svg
network_clock_hand.svg
```

Dynamic connection lines and packet movement should use QML Shapes or Canvas.

## 11.5 DNS visual states

### Managed and healthy

- Shield closed
    
- Check visible
    
- Packets flow through
    
- Primary/success glow
    
- Text: `Protected`
    

### Managed but failed test

- Shield warning state
    
- Packet flow stops at shield
    
- Warning icon
    
- Text: `DNS needs attention`
    

### Managed DNS disabled

- Shield opens or becomes transparent
    
- Packets still reach computer
    
- Neutral color
    
- Text: `Standard DNS`
    

### Unknown/loading

- Neutral shield
    
- Indeterminate thin orbit
    
- Text: `Checking`
    

### Error

- Connection line becomes interrupted
    
- Error badge
    
- Text remains short
    
- Full explanation goes into an inline message panel
    

## 11.6 DNS interactions

Clicking the shield opens a compact action sheet.

Show only actions valid for the current state.

Examples:

Managed off:

- Enable managed DNS
    
- Test connection
    

Managed on:

- Test DNS
    
- Disable managed DNS
    
- Restore previous DNS
    

Do not show nine equal action rows.

Every system-changing DNS action must use confirmation and authentication when required.

## 11.7 Sudo clock

Preferred diameter:

```text
280 px
Minimum: 230 px
Maximum: 320 px
```

Clock target positions:

```text
5 minutes: left
15 minutes: top
30 minutes: right
Default: bottom
```

Central lock:

```text
84 × 96 px
```

States:

### Active cached access

- Lock open
    
- Remaining-time ring decreases if reliable remaining time is available
    

### Policy selected but no active cache

- Lock closed
    
- Selected timeout marker remains highlighted
    

### Locked now

- Lock closes using 180 ms animation
    
- Success badge appears
    

Do not fake remaining time when the backend only reports configured timeout.

## 11.8 Sudo controls

Labels remain:

```text
5 min
15 min
30 min
Default
Lock now
```

Selected policy uses accent.

Reset to default is not hidden behind an unlabeled icon.

## 11.9 Confirmation preview

Before changing DNS or sudo:

Show:

```text
Current → New
```

Examples:

```text
Standard DNS → Managed DNS
15 min → 5 min
```

Modal dimensions:

```text
Preferred width: 540 px
Minimum: 440 px
Maximum: 620 px
```

Escape cancels safely.

Backdrop does not close.

## 11.10 Backend mapping

Network status currently returns nested data:

```text
network.dns
network.sudo
```

Normalize parsed status into explicit UI fields where possible:

```text
dns.managed
dns.healthy
dns.provider
dns.summary

sudo.policyMinutes
sudo.cacheActive
sudo.summary
```

Do not repeatedly parse human-facing output strings in multiple QML components.

Parse once in Python or one normalization layer.

Actions:

```text
network/dns_check
network/dns_on
network/dns_off
network/dns_rollback

network/sudo_5
network/sudo_15
network/sudo_30
network/sudo_lock
network/sudo_reset
```

---

# 12. PAGE 6 — MAINTENANCE

## 12.1 Goal

The user must see:

- What update stage is running
    
- What finished
    
- Where an error occurred
    
- Which backup can be restored
    
- Whether the system remains safe
    

## 12.2 Preferred layout

```text
Maintenance stack: 7 columns
Backup/diagnostics panel: 5 columns
```

Hero stage:

```text
Preferred: 620 × 500 px
Minimum: 500 × 410 px
Maximum: 720 × 580 px
```

## 12.3 System stack visual

Use six layered system plates.

Stages:

1. Authorization
    
2. Backup
    
3. Compatibility
    
4. Caelestia
    
5. YESKO
    
6. Verification
    

Preferred individual layer:

```text
Width: 380 px
Height: 64 px
```

Stack vertical overlap:

```text
18–22 px
```

Perspective offset per layer:

```text
x: 5 px
y: 16 px
```

Whole stack centered.

## 12.4 SVG layers

```text
maintenance_layer_back.svg
maintenance_layer_surface.svg
maintenance_layer_edge.svg
maintenance_layer_highlight.svg
maintenance_layer_check.svg
maintenance_layer_warning.svg
maintenance_layer_error.svg
maintenance_snapshot_card.svg
maintenance_tool_spark.svg
```

Use the same base layer asset for all stages.

Stage icon and label remain QML.

## 12.5 Stage states

### Waiting

- Neutral
    
- 55% opacity
    
- No animation
    

### Running

- Full opacity
    
- Accent edge
    
- Soft pulse
    
- Small tool/spark movement
    
- No fake checkmark
    

### Success

- Success edge
    
- Check icon
    
- Layer settles 3 px into stack
    

### Warning

- Warning edge
    
- Warning icon
    

### Error

- Error edge
    
- Error icon
    
- Other completed layers stay successful
    
- Failed layer remains visually identifiable
    

### Cancelled

- Neutralized active stage
    
- Cancel icon
    
- Previous completed stages remain
    

## 12.6 Progress rules

Use backend event stages directly.

Do not convert stages into fake numeric percentages.

Task pill:

```text
4/6
```

Maintenance page:

```text
Updating Caelestia
Step 4 of 6
```

If the package updater emits reliable progress, show it only inside stage 4.

## 12.7 Main update action

Primary button:

```text
Update Caelestia safely
```

Preferred:

```text
Width: 210 px
Height: 48 px
```

Before update, confirmation explains:

- Backup will be created
    
- Compatibility will be checked
    
- YESKO integration will be restored
    
- Rollback snapshot will remain
    

Then authentication.

## 12.8 Backup cards

Display up to three recent snapshots.

Preferred card:

```text
Width: 320–360 px
Height: 76 px
Gap: 10 px
```

Show:

- Date/time
    
- Complete/incomplete status
    
- Optional size if reliably known
    

Do not display raw snapshot path by default.

Full path appears in Details.

Empty state:

```text
No backups yet
```

with a safe Create backup action if supported.

## 12.9 Rollback

Selecting a backup creates a visual comparison:

```text
Current state → Selected snapshot
```

Rollback confirmation must display:

- Backup date
    
- Files/areas affected
    
- Whether the current state will be preserved
    
- Recovery information
    

Final button text:

```text
Restore Aug 1 backup
```

Do not use only `Confirm`.

Rollback never begins from a single card click.

## 12.10 Diagnostics

Show module diagnostics as a visual grid.

Seven module nodes:

- Input
    
- Media
    
- Power
    
- Network
    
- Maintenance integration
    
- Tools
    
- Core
    

Node:

```text
52 × 52 px
```

Status:

- Pass
    
- Warning
    
- Fail
    
- Not checked
    

Running diagnostics:

- Nodes activate one by one when possible.
    
- If backend only provides final output, show indeterminate scan until complete.
    
- Do not fake per-module completion.
    

Click failed node:

- Human-readable result
    
- Retry/Fix action if valid
    
- Show technical details
    

## 12.11 Error result

Example:

```text
Caelestia could not be updated.
Your previous configuration is still available.
A rollback snapshot was created.
```

Actions:

- Try again
    
- View backup
    
- Show technical details
    

## 12.12 Backend mapping

Update events:

```text
authentication
snapshot
preflight
update
reapply
verify
```

Map:

```text
authentication → Authorization
snapshot       → Backup
preflight      → Compatibility
update         → Caelestia
reapply        → YESKO
verify         → Verification
```

Diagnostics operation:

```text
module: health
ownerPage: maintenance
```

---

# 13. PAGE 7 — TOOLS

## 13.1 Goal

The user must understand:

- Which tools are installed
    
- Which tool can be opened
    
- How to align animation frames visually
    
- Which settings are advanced
    

## 13.2 Preferred layout

Top launcher dock:

```text
Full width
Height: 150–180 px
```

Bottom:

```text
Align canvas: 8 columns
Align controls: 4 columns
```

## 13.3 Launcher dock

Tools:

- Syncthing
    
- Codex
    
- Claude
    
- Gemini
    

Preferred tile:

```text
Width: 150–180 px
Height: 124 px
Gap: 16 px
```

Each tile contains:

- 48 px unique icon
    
- Tool name
    
- Installed state dot
    
- Optional active state
    

Do not use the same robot icon for all AI tools.

Hover:

- Lift 2 px
    
- Icon moves upward 2 px
    
- Label remains visible
    
- Duration 120 ms
    

Press:

- Scale 98%
    
- 70 ms
    

Unavailable:

- 50% opacity
    
- `Not installed`
    
- No misleading Open button
    

## 13.4 Tool SVG assets

Create simple original geometric icons if official brand assets are not already available and permitted.

Do not imitate protected logos inaccurately.

Use distinct concepts:

```text
Syncthing: connected circular nodes
Codex: terminal cube
Claude: soft star/abstract reasoning mark
Gemini: twin sparkle/dual diamond
```

## 13.5 Zugeer Align canvas

Preferred canvas:

```text
Width: 650 px
Height: 440 px
Minimum: 520 × 360 px
Maximum: 760 × 520 px
```

Canvas contains:

- Frame preview
    
- Frame stack depth
    
- Vertical anchor line
    
- Foot line
    
- Center marker
    
- Timeline
    
- Range handles
    

## 13.6 Frame visual

If source folder contains frames:

- Show selected frame
    
- Show up to three previous/next frames at low opacity
    
- Use onion-skin effect only when helpful
    

Frame container:

```text
Maximum preview size: 480 × 320 px
```

Preserve image aspect ratio.

Empty state:

- Folder icon
    
- `Choose a frame folder`
    
- Choose folder button
    

## 13.7 Anchor line

Vertical line:

```text
Width: 2 px
Handle: 24 × 32 px
```

Mouse:

- Drag horizontally
    

Keyboard:

- Left/right: 1 px
    
- Shift + left/right: 10 px
    

Display exact value only near the handle while adjusting.

## 13.8 Foot line

Horizontal line:

```text
Height: 2 px
Handle: 32 × 24 px
```

Mouse  
  
  
  
\Тэр 2.5D object-уудыг бэлэн газраас татах биш, 3 аргаар өөрсдөө бүтээнэ.

Хамгийн зөв арга — SVG layer + QML animation

YESKO Control Center-д энэ нь хамгийн тохиромжтой.

Жишээ нь Battery object:

battery_shadow.svg
battery_shell_back.svg
battery_fill_mask.svg
battery_shell_front.svg
battery_glass.svg
battery_shield.svg
battery_lightning.svg

Эдгээрийг давхарлаж тавина:

Shadow
↓
Battery back
↓
Dynamic charge fill
↓
Particles
↓
Battery front
↓
Glass highlight
↓
Shield / lightning
SVG-г хаана хийх вэ?
Figma
Inkscape
Adobe Illustrator

Figma эсвэл Inkscape дээр энгийн shape, gradient, shadow ашиглан зурна. Layer бүрийг тусдаа SVG болгон export хийнэ.

QML нь:

Battery хэдэн хувьтайг дүүргэнэ
Ring хөдөлгөнө
Charging particle явуулна
Hover/press animation хийнэ
Өнгийг dark/light theme-ээр солино
1. QML-ээр шууд хийх зүйлс

Дараахыг SVG болгох шаардлагагүй:

Circle
Ring
Progress arc
Glow
Border
Gradient
Shadow
Moving particle
Connection line
Selection outline
Hover effect

Эдгээрийг QML:

Rectangle
Shape
Canvas
Gradient
OpacityMask
DropShadow
Repeater
NumberAnimation

ашиглан шууд хийнэ.

Жишээ нь Power-ийн 80 / Auto / 100 ring бүхэлдээ QML байна.

SVG зөвхөн battery-ийн shell, shield зэрэг хэлбэрт ашиглагдана.

2. AI-аар эхний дүрсийг гаргуулах

AI image generator-д иймэрхүү prompt өгч болно:

A clean futuristic 2.5D battery object for a desktop system control panel,
front three-quarter view, rounded rectangular battery shell,
transparent glass front, layered construction, soft depth,
minimal premium UI style, no text, centered, transparent background

Гэхдээ AI-аас гарсан PNG-г шууд ашиглах нь муу:

Өнгийг theme дагаж солиход хэцүү
Battery fill хөдөлгөхөд хэцүү
Resolution муудна
Layer салангид биш

Тиймээс AI зураг нь зөвхөн reference болно.

Дараа нь Figma/Inkscape дээр дахин vector зурна.

3. Blender ашиглах арга

Хэрэв үнэхээр 3D чанартай object хүсвэл Blender дээр хийж болно.

Workflow:

Blender model
→ Orthographic camera
→ Transparent render
→ Shadow, back, front, glass-ийг тусдаа render
→ PNG layer болгож QML-д давхарлах

Гэхдээ энэ нь:

Илүү хүнд
Theme өнгө өөрчлөхөд хэцүү
QML animation-тай холбоход төвөгтэй
Олон asset үүсгэнэ

YESKO Control Center-д Blender-ийг зөвхөн:

Battery shell
Core orb
Maintenance stack

гэсэн 2–3 гол object дээр ашиглаж болно.

Гэхдээ эхний хувилбарт SVG илүү зөв.

Page бүрийн object-ийг яаж хийх вэ?
Home — Core orb

QML:

3–4 circle
Radial gradient
Glow
Orbit ring
Module nodes

SVG бараг хэрэггүй.

CoreOrb.qml
StatusNode.qml
ConnectionLine.qml
Input — Keyboard

SVG:

Keyboard base
Surface
Highlights

QML:

Keycap
Key text
Selected glow
Hotkey state

Keyboard бүхэлдээ нэг зураг байж болохгүй. Key бүр дарагдах ёстой.

Media — Lyrics preview

QML:

Monitor frame
Floating lyrics card
Transparent/solid background
Resize handles

SVG хэрэггүй эсвэл зөвхөн жижиг media icon ашиглана.

Power — Battery

SVG:

Shell
Glass
Shield
Lightning

QML:

Charge fill
Ring
Particle
Mode selection
Error state
Network — Shield

SVG:

Shield front/back
Globe
Computer
Lock

QML:

Data line
Packet animation
Status glow
DNS state
Clock ring
Maintenance — Stack

SVG:

Нэг system layer shape

QML:

6 удаа давтаж байрлуулах
Stage icon
Stage color
Progress animation
Error/success states

6 тусдаа SVG хийх шаардлагагүй. Нэг layer asset-ийг дахин ашиглана.

Tools — Launcher dock

SVG:

Tool icon-ууд

QML:

Cards
Hover
Installed state
Active dot

Zugeer Align canvas нь бараг бүхэлдээ QML байна.

Миний санал болгож буй яг workflow
1. Эхлээд QML rectangle, gradient-аар rough prototype хийнэ
2. Хэмжээ, байрлал, interaction-аа батална
3. Дараа нь Figma/Inkscape дээр shell SVG зурна
4. SVG layer-уудыг тусдаа export хийнэ
5. QML-д layer болгон давхарлана
6. Backend state-тай холбоно
7. Hover/loading/error animation нэмнэ
8. Dark/light theme дээр шалгана
Хийж болохгүй зүйл
AI-аас гарсан нэг PNG-г бүх object болгох
Бүх battery-г нэг SVG болгох
Text-ийг SVG дотор бичих
Progress болон state-ийг image дотор bake хийх
3D model-ийг QML-д realtime эргүүлэх
Shadow/glow бүрийг PNG болгох
Хамгийн зөв хуваарилалт
70% QML shapes + animation
25% layered SVG
5% Blender эсвэл AI reference

Ингэвэл object-ууд 2.5D харагдана, гэхдээ хөнгөн, responsive, theme-тэй, backend state-тай ажиллана.