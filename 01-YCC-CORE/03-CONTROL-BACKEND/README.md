# CONTROL-BACKEND

This folder owns the non-visual YESKO Control Center backend: the Python
action/status contracts, manifest, updater, native authentication broker, and
regression tests. It is launched through `bin/yesko-control` and supplies the
stable launcher used by the GUI.

Presentation code stays in the sibling `01-CLI-DESIGN/` and `02-GUI-DESIGN/`
folders. Independent tool implementations stay at the repository root,
including `02-SCREEN-TO-TEXT/` and `03-HOTKEY-TO-TEXT/`.

```bash
make check
./bin/yesko-control update check --json
./bin/yesko-control update backup --json
./bin/yesko-control update reapply --json
```

The manifest deliberately uses suite-relative paths so the checkout can move
without embedding machine-specific source locations. Host integrations and
user state remain at their required XDG, Hyprland, systemd, and archive paths.

Wallpaper belongs to stock Caelestia. Updates rebuild the local shell from the
installed stock tree and apply only the YCC integration. Reapply restores the
six files touched by the retired wallpaper patch and checks their stock hashes.
It does not reinstall a wallpaper controller.

Metadata edits use the backend's `metadata` action: a locked, revision-checked
atomic save preserves sibling cards and unknown fields. A conflicting or
corrupt file produces an error and leaves the editor's draft available. Hyprland
configuration actions restore the previous file if reload/validation fails.

Snapshot schema 4 records payload SHA-256 and target fingerprints. Restore
accepts only managed targets, validates archive members before extraction, and
stages all targets before swapping them. A restore journal supports recovery
after interruption. Reapply rolls back caught errors; abrupt termination during
reapply itself still requires an explicit snapshot rollback.

Status reports distinguish configuration from live health, and include overlay
source/runtime drift. Task completion requires a matching final backend event;
process exit alone cannot turn a missing result into success. UI and task output
buffers are bounded, while command output is spooled to temporary disk files.
