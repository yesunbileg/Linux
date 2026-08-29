# FOUR-FINGER OCR

A minimal raw-touchpad reader maps one stationary four-finger tap to the
canonical `~/.local/bin/screen-to-text` OCR selector.

It blocks in `poll(2)` while idle, does not grab the input device, and does not
modify Caelestia/Hyprland gestures. Three-finger gestures, four-finger swipes,
scroll speed, and pointer sensitivity therefore stay under their current
owners. The saved calibration accepts at most 250 ms and 4% movement.

The user service is `yesko-four-finger-ocr.service`. The detector is built by
`scripts/build-four-finger-ocr` and can be checked without input access using:

```sh
bin/four-finger-ocr --self-test
```
