# YESKO UI Design System Foundation

## Canvas and responsiveness

- Minimum window: 1024×680
- Preferred canvas: 1360×840
- Maximum useful window: 1680×980
- Maximum centered content width: 1240
- Scale: `clamp(min(width/1360, height/840), 0.86, 1.14)`
- Compact: window below 1180 or content below 880
- Preferred: 1180–1535
- Wide: 1536+

The source of truth is `qml/yesko/design/DesignMetrics.qml`.

## Theme roles

`ThemeRoles.qml` binds the UI to Caelestia Material 3 palette roles. Pages and shared components must use semantic roles such as `accent`, `success`, `warning`, `error`, `surfaceHigh`, and `textSecondary`, rather than inventing page colors.

Fallback success/warning colors are selected from the current surface luminance:

- Dark success: `#5FD39A`
- Light success: `#167A4B`
- Dark warning: `#FFC857`
- Light warning: `#8A5A00`

## Motion

`MotionTokens.qml` is the single source of truth for interaction motion:

- Hover: 90–120 ms
- Press: 60–80 ms to 0.98 scale
- Release: 120–160 ms
- Page: 180 ms, 12 px, OutCubic
- Reduced motion: 100 ms fade and no translation/scale
- Hover lift: maximum 2 px

## Depth

- Level 0: background
- Level 1: cards — y 6, blur 18
- Level 2: hero — y 14, blur 32
- Level 3: floating modal/task panel — y 20, blur 48

## Usage rules

- New YESKO components/pages must import `qs.modules.yesko.design`.
- Use `DesignMetrics` for dimensions, spacing, radius, typography, icons, and breakpoints.
- Use `ThemeRoles` for semantic colors.
- Use `MotionTokens` for durations, easing, offsets, press scale, and reduced motion.
- Dynamic visual state belongs in QML; static shell geometry may use layered SVG.
- Do not scale primary body text below the declared minimum typography values.
- Do not stretch main content beyond 1240 px.
