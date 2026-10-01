# Microsoft Calculator source audit

This project uses the official Microsoft Calculator repository as a behavior
and resource reference. Windows XAML and WinUI code is not built on Linux; the
relevant behavior is reproduced in the native Qt/QML implementation instead.

## Reference material

- Repository: <https://github.com/microsoft/calculator>
- Current Standard view model: <https://github.com/microsoft/calculator/blob/main/src/CalcViewModel/StandardCalculatorViewModel.cpp>
- License: the repository is published under the MIT license.

The repository's README identifies immediate command evaluation, infinite
precision for basic arithmetic, Standard/Scientific/Programmer modes, memory,
history, and conversion features as part of the Calculator application. The
Standard view model delegates button actions to the calculator manager rather
than evaluating a JavaScript expression string.

## Relevant source observations

The current `StandardCalculatorViewModel.cpp` contains the following
source-level details used when shaping this port:

- Standard mode declares a precision budget of 16 digits for its view model.
- The initial display is `0`.
- Editing, unary-operator, binary-operator, operand, negate, and decimal input
  states are tracked separately.
- Button presses are routed through the Standard calculator manager, including
  clear/clear-entry handling and memory commands.
- Standard mode is command-sequential; it is not a normal precedence-based
  JavaScript expression evaluator.

These are source observations, not a claim that every current Windows visual
token or undocumented edge case has already been cloned. The Microsoft source
can change, so later calibration should record the exact commit or Windows
Calculator package version used for comparison.

## Linux implementation mapping

| Windows/reference concern | Current Linux implementation |
| --- | --- |
| Sequential Standard operations | `CalculatorEngine` accumulator + pending operation state machine |
| Exact basic arithmetic | GMP `mpq_class` rational values |
| Square root | MPFR calculation converted to a bounded decimal/rational result |
| Display formatting | Centralized C++ decimal, grouping, sign, and scientific fallback logic |
| Button visual states | Reusable `CalcButton.qml` variants and state colors from theme tokens |
| Geometry calibration | `qml/theme/Metrics.qml` |
| Dark/light colors | `qml/theme/WindowsDark.qml` and `WindowsLight.qml` |
| Future source/reference comparison | `reference/`, `tools/compare_reference.py`, and this audit |

## Known source/reference gaps

- The current port covers the Standard shell and core controls; persistent
  History, full menu navigation, and other modes remain future work.
- Percentage edge cases and square-root display rounding need comparison with
  a frozen Windows build.
- The initial metrics and color values are calibration-ready, not screenshot
  verified. Font rasterization also remains platform-dependent.
- The physical Calculator key was observed as `KEY_CALC (140)` /
  `XF86Calculator`; the managed Hyprland integration binds the key alone to YCC
  and `Super+XF86Calculator` to the Calculator;
  `docs/hardware-key-audit.md` records the verified integration.
