# YESKO Layered SVG + QML Asset Pipeline

## Composition target

- 70% QML shapes and live animation
- 25% layered SVG static shells
- 5% Blender or generated-image reference only

## Directory rules

- `svg/source/` contains readable editable SVG source.
- `svg/optimized/` contains Qt-tested optimized output.
- `reference/` may contain design references, never live state assets.
- Every production asset has provenance/license metadata in `asset-metadata.json`.

## Naming

Use `<page>_<object>_<layer>.svg`, for example:

- `power_battery_shell_back.svg`
- `power_battery_shell_front.svg`
- `power_battery_glass_highlight.svg`
- `network_shield_check.svg`

Layer names describe function, not a color or one temporary state.

## SVG rules

- Transparent canvas.
- Explicit `viewBox`.
- No user-facing text.
- No baked progress, percentage, loading state, status color, or shadow animation.
- No embedded base64/raster image.
- Independently moving parts are separate files or groups exported separately.
- Dynamic tint/fill/rings/particles/selection/focus live in QML.
- Avoid filters unsupported by Qt SVG; use simple fills, strokes, gradients, and paths.
- Keep source readable; optimization must preserve IDs needed by documentation.

## Validation

For every asset verify:

- valid XML
- root SVG has a viewBox
- no `<image>` element
- no `<text>` element
- no external network reference
- transparent background
- no clipping at minimum/preferred/maximum display sizes
- dark/light compatibility
- 1×, 1.25×, 1.5×, and 2× scale

AI-generated images may guide shape exploration but are not shipped as one flattened stateful PNG.

## Input production layers

The Input page keeps dynamic key labels, assignment status, focus, pointer motion, and scroll motion in QML. The following SVG files contain only static shell geometry:

- `svg/input/input_keyboard_deck_back.svg`
- `svg/input/input_keyboard_deck_surface.svg`
- `svg/input/input_keyboard_deck_highlight.svg`
- `svg/input/input_touchpad_frame.svg`

## Production canonical-file policy

YESKO production SVGs are intentionally tiny, readable, and already Qt-safe. For these files the canonical path under `svg/<group>/` is both the editable source and optimized output, and metadata therefore points `source` and `optimized` to the same file. The `svg/source/` and `svg/optimized/` template pair remains an example for future complex exports that require a separate optimization pass.

## Theme-adaptive semantic glyphs

Success, warning, and error SVGs contain neutral white glyph geometry only. Runtime QML provides semantic background, border, glow, opacity, and focus colors through `ThemeRoles`. This prevents baked dark-theme colors from becoming incorrect in a light theme.

Decorative shell highlights may use white/black opacity because they are material-light layers rather than semantic state colors. Tool launcher artwork may use distinct original colors because those colors identify the tool rather than success or failure.

## Production validation command

```bash
python tools/validate_yesko_assets.py --json
python tools/validate_yesko_assets.py --render-dir docs/yesko-ui/evidence/task13-assets
```

The validator checks metadata completeness, canonical source/optimized paths, valid XML and viewBox, forbidden Qt-unsafe elements, embedded/external references, and non-empty raster output at 1×, 1.25×, 1.5×, and 2×. `AssetPreview.qml` provides an in-QML dark/light, minimum/preferred/maximum, and scale gallery.
