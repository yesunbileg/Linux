# Local user data

This directory holds YESKO data that belongs to this checkout but must never be
committed or included in a release. The current files are `hotkey-notes.json`
and optional local recovery copies such as `hotkey-notes.backup.json`.

`yesko-control update reapply` restricts this directory to the current user.
The JSON files remain ignored by Git.
