# FOUR-FINGER OCR

A minimal raw-touchpad reader maps one stationary four-finger tap to a shortcut
recorded and saved from YCC's Input page. The initial `Super+Shift+T` value
preserves the Screen to Text action, and can be replaced with combinations such
as `Alt+T` or `Super+T`.

It blocks in `poll(2)` while idle, does not grab the input device, and does not
modify Caelestia/Hyprland gestures. Three-finger gestures, four-finger swipes,
scroll speed, and pointer sensitivity therefore stay under their current
owners. The saved calibration accepts at most 250 ms and 4% movement.

The user service is `yesko-four-finger-ocr.service` (the retained runtime name
avoids a second/duplicate service). The detector is built by
`scripts/build-four-finger-ocr` and can be checked without input access using:

```sh
bin/four-finger-ocr --self-test
```

`bin/four-finger-tap-control` owns validation, raw-keyboard recording, and the
atomic `shortcut=` update in `config/four-finger-ocr.conf`. During recording it
briefly grabs readable keyboard devices so an existing global binding is not
also fired; cancellation keeps the previous shortcut.

The build embeds a SHA-256 fingerprint of the source and build recipe.
The installer stages the executable, restarts an already-running service,
and verifies the live process against the deployed binary. On failure it
restores the previous executable and service state.
Run scripts/build-four-finger-ocr --verify-live for a read-only drift check.
