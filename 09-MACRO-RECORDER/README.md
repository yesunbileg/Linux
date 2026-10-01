# YESKO ACTION MACRO RECORDER

Six local Hyprland macro slots can each be assigned one unique `Alt+Num0` through
`Alt+Num9` shortcut from YCC. These bindings use only the right-side numpad and
work while Num Lock is on; the keyboard's top number row is untouched. Recording is armed
from YCC, starts on the first `Alt+F9`, and saves on the next `Alt+F9`.
`Alt+F9` also aborts playback.

The recorder stores physical keyboard events, left/right/middle clicks at
Hyprland logical coordinates, relative timing, sampled cursor paths, and
semantic touchpad actions. Mouse and touchpad cursor motion share the same
device-independent screen path, sampled only while movement is active at no
more than 60 Hz. With Hyprland `follow_mouse=1`, playback also focuses the
visible window crossed by that sampled path, matching physical mouse/touchpad
movement without storing a window identity. Raw touch contact states and
coordinates, scroll deltas, and window readiness rules are never stored.
Playback follows only the recorded timing.

Macro storage uses a small metadata-only `index.json` plus one immutable,
checksum-addressed `slots/<slot>-<hash>.json.gz` event file per saved slot under
`~/.local/state/yesko/macro-recorder/`. Event rows use delta timing and compact
type codes (`m`, `k`, `b`, `a`), then deterministic gzip compression. Rename
updates only the atomic index; record and delete atomically switch or remove one
slot artifact without rewriting other macros. Playback decompresses only the
selected slot.

The first v2 read automatically migrates a valid legacy `slots.json` and keeps
the original as `slots.v1.backup.json`. Index and slot files use mode `0600`,
their directories use `0700`, and playback verifies compressed size, SHA-256,
schema, event count, and expanded-size limits before injecting input. No idle
daemon or polling service is installed.
