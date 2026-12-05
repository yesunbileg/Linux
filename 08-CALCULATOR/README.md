# 08-CALCULATOR — YESKO Windows Calculator

This folder owns the native Qt 6/QML Standard Calculator that opens from
`Super` plus the keyboard's dedicated `KEY_CALC` / `XF86Calculator` button. It is the calculator
shown by the active `yesko-win-calc` app, not the old `qalc` launcher backend.

The complete application source, tests, desktop entry, converter, and
Hyprland-key audit live here so the calculator is part of the YESKO Control
Center source tree.

## Build

The current machine already provides Qt 6.11.1, CMake, Ninja, GMP and MPFR.

```bash
cmake -S . -B build -G Ninja -DBUILD_TESTING=ON
cmake --build build
ctest --test-dir build --output-on-failure
```

Optional local installation (including the desktop entry):

```bash
cmake --install build --prefix "$HOME/.local"
```

Run the native application:

```bash
./build/yesko-win-calc
```

## Keyboard input

Enter and keypad Enter evaluate the current calculation, including after clicking
a number, operator, or clear button. Tab moves between calculator buttons; Space
activates the focused button. Escape clears, Delete clears the current entry,
and Backspace edits it. Ctrl/Alt/Meta shortcuts do not enter calculator digits.
Money Converter input stays separate from the Standard calculation.

`ctest` runs both the engine suite and mouse/keyboard integration tests against
the production QML. The integration suite uses Qt's offscreen platform, so it
does not move desktop focus.

## Current status

The first milestone includes a frameless Wayland window, custom title bar,
dark calibration tokens, Standard layout, mouse and keyboard input, immediate
evaluation, high-precision rational arithmetic, memory controls, a lightweight
menu shell, single-instance activation, and a Money Converter opened from the
memory-row chevron.

`Super+Calculator` toggles the existing window: hidden/closed starts
or shows it, and a second press hides it without terminating the process. The
custom titlebar intentionally has no minimize, maximize, or close controls.

Visual values are source-informed starting values and are **calibration-ready**;
they are not claimed to be reference-calibrated until real Windows captures are
available.

## Font behavior

Segoe UI Variable / Segoe UI is requested by QML where available and falls back
to the system sans-serif family. Microsoft font files are not bundled.

## Hyprland integration

The executable identity is `yesko-win-calc`. The build itself changes no
system configuration. After auditing the active Lua-based Hyprland setup, a
minimal class-scoped float/size/right-top rule was added to the user override
with a dated backup. The physical key was then observed as `KEY_CALC (140)` /
`XF86Calculator`. The managed YCC integration binds the key alone to YCC and
`Super+XF86Calculator` to this application.

The applied, class-scoped Lua rule is documented in
`docs/hyprland-snippet.lua`. Its size and margins are logical starting values
and remain calibration-pending for the 1.25-scaled monitor.

The exact read-only hardware audit is documented in
`docs/hardware-key-audit.md`.

## Reference calibration

Reference files belong under `reference/`. Once captures are supplied, run:

```bash
python tools/compare_reference.py reference/windows.png reference/arch.png --out reference/diff
```

See `docs/STATUS.md` for the exact implementation and verification state.

The source-level decisions and current port boundaries are recorded in
`docs/SOURCE-AUDIT.md`.

The converter design and data-provider audit are recorded in
`docs/CURRENCY-CONVERTER-AUDIT.md`.

The GUI Control Center's `Others` page is intentionally informational only; it
does not duplicate the calculator UI or add a second launch button. The
`Super+Calculator` remains the direct entry point.
