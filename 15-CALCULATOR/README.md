# CALCULATOR

This feature folder keeps the working Caelestia calculator implementation
inside the YESKO Control Center checkout.

## Contents

- `qml/modules/launcher/items/CalcItem.qml` — launcher result item for the
  `calc ` action prefix.
- `plugin/src/Caelestia/qalculator.hpp` and `qalculator.cpp` — the QML
  singleton and libqalculate-backed evaluation service.

The implementation is a source consolidation of the currently working
Caelestia calculator. Its live shell/plugin build remains owned by the
Caelestia source tree so moving this copy does not interrupt the existing
calculator. Required runtime dependencies are Qt Concurrent, libqalculate,
and `wl-copy` for copying a result.

The YESKO GUI `Others` page only documents that this feature exists. It does
not expose a calculator action, button, or execution control.
