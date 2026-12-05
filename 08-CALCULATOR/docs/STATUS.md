# Implementation status

Updated: 2026-10-29

## Keyboard and entry repair verification (2026-10-29)

- Reproduced the reported `C` click, `11000*15`, Return sequence against
  production QML: the old focused button handler cleared the result to `0`.
- Return/keypad Enter now evaluate after mouse input. Space activates a focused
  button once per press; Tab can focus calculator buttons. Ctrl/Alt/Meta chords
  and converter input do not feed Standard calculations.
- CE now evaluates with the displayed zero operand; entering a decimal operand
  preserves the pending expression.
- CMake build and both CTest suites passed: real-engine cases and production-QML
  mouse/keyboard integration running on Qt's offscreen platform.
- Installed the rebuilt executable under `~/.local/bin`, preserving the prior
  binary in `~/.cache/ycc-calculator-fix-backups/`. Verified that the installed
  executable creates the native Wayland calculator window. Exact calculation
  regressions were verified by the automated QML tests.
- The broader YCC backend run passed 60 tests and skipped one installed-overlay
  check; its QML source/import validators passed. The combined `make check`
  still fails its final repository-wide whitespace check on pre-existing
  `03-HOTKEY-TO-TEXT/config/runtime/snippets/alt-q.txt` and `alt-s.txt` edits.

## Implemented

- Native CMake/Ninja Qt 6 project owned by `08-CALCULATOR/`.
- Native C++ engine using GMP rational arithmetic and MPFR square-root conversion.
- Immediate Standard-mode evaluation, repeated equals, editing, unary operations,
  percentage, errors, and memory operations.
- Frameless QML window with custom title bar and Windows-like Standard layout.
- Titlebar control buttons removed; `Super+Calculator` is the
  show/hide toggle.
- Centralized geometry and dark/light theme token components.
- Mouse states, disabled memory states, keyboard input, menu shell, and app identity.
- QLocalServer/QLocalSocket single-instance activation.
- Desktop entry and audited, class-scoped Hyprland Lua placement rule.
- Physical Calculator key audited as `KEY_CALC (140)` / `XF86Calculator`; the
  managed YCC Lua configuration binds the key alone to YCC and the Super chord
  to the installed calculator executable.
- Memory-row chevron replaced with a searchable MNT/USD-first Money Converter,
  cached keyless rates, swap, refresh, and offline fallback.
- Engine unit-test target and screenshot comparison tool.

## Verified after build

- `cmake -S . -B build -G Ninja -DBUILD_TESTING=ON`
- `cmake --build build`
- `ctest --test-dir build --output-on-failure`
- Wayland runtime smoke test: client class `yesko-win-calc`, floating `360×600`,
  right-top at logical `(1160,16)` on the current `1536×864` logical monitor.
- Keyboard smoke test: `wtype '2+3='` displayed `5`.
- Single-instance smoke test: second launch exited successfully without a
  duplicate Hyprland client.
- Screenshot capture: current 1.25 scale produced a `450×750` physical window.

These entries are updated only after the commands actually run successfully.

## Calibration pending

- Exact Windows Calculator version/build and screenshot-difference tuning.
- Final geometry, RGB tokens, font metrics, icon geometry, and animation timings.
- Final Wayland compositor placement calibration at 125% scale on the target monitor.
- Final reference calibration against a frozen Windows Calculator capture.
- Money Converter screenshot calibration against a frozen Windows reference.

## Future

- Persistent History panel and restore actions.
- Full menu navigation and additional modes.
- Light-theme visual calibration.
- Screenshot-difference tuning and final Windows/Arch behavior comparison.
