# YESKO Shared Component System

## Foundations

All shared components consume:

- `DesignMetrics` for size/spacing/radius/type/depth
- `ThemeRoles` for semantic colors
- `MotionTokens` for timing/easing/reduced motion

## Interactive primitives

- `VisualActionButton`: labelled action with primary/tonal/text/danger variants and idle/loading/success/warning/error states.
- `VisualIconButton`: compact icon-only action with an accessible label.
- `StatusNode`: circular page/module state control.
- `ModeTile`: radio-like visual mode selection.
- `TaskPill`: compact operation summary.
- `CommandPalette`: keyboard-searchable action/page list.
- `ConfirmSheet` / `AuthSheet`: safe modal foundations with explicit cancellation.
- `AdvancedDrawer`: progressive disclosure for rare settings.

## Display primitives

- `GlassPanel`, `HeroStage`, `FocusRing`, `StatusBadge`, `GaugeArc`
- `TaskDrawer`, `InlineMessage`, `EmptyState`, `LoadingSkeleton`
- `Tooltip`, `ResponsiveGrid`, `OrbitSelector`

## Rules

- Generic components never invoke YESKO backend actions directly.
- Callers pass data and handle signals.
- User-facing text is QML, never embedded in SVG.
- Loading does not change a button's width.
- Press scale is 0.98; hover lift is at most 2 px.
- Keyboard activation uses Enter/Return/Space.
- Dangerous confirmation defaults focus to Cancel.
- Repeating motion pauses or becomes static under reduced motion.
