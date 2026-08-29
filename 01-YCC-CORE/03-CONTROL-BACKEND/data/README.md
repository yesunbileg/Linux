# Local user data

This directory holds YESKO custom data that belongs to this checkout and is
tracked with the source. The current files are `hotkey-notes.json` and its
local recovery copy `hotkey-notes.backup.json`, plus the editable Others feature
cards in `other-features.json` and `other-features.backup.json`. Editable
Browser Scripts card text is stored in `browser-scripts.json`, with
`browser-scripts.backup.json` as its recovery copy.

`yesko-control update reapply` restricts this directory to the current user.
Generated caches, secrets, and OS runtime state remain outside the tracked
custom data set.
