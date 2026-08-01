# Install and Run YESKO Control Center

## 1. Keep the release folder in a stable location

Extract `YESKO-CONTROL-CENTER-FINAL.zip`. The project path is used by the `yesko-control` symlink, so do not immediately move or delete the extracted folder after applying it.

```bash
unzip YESKO-CONTROL-CENTER-FINAL.zip
cd YESKO-CONTROL-CENTER
```

## 2. Review the machine-specific paths

Open `manifest.json` and confirm:

- Caelestia QML target
- Caelestia `shell.qml`
- Hyprland keybind paths
- `/mnt/work/...` tool paths
- snapshot root
- snapshot paths

Do not change paths blindly. A missing optional module should appear unavailable; a wrong destructive-system path must be corrected before running actions.

## 3. Run computer-independent checks

```bash
python -m unittest discover -s tests -v
python tools/validate_qml_source.py
python tools/validate_qml_imports.py
python tools/validate_yesko_assets.py
python tools/validate_package.py
```

On the actual Arch/Caelestia machine, also install/use Qt's `qmllint` and validate against the installed Caelestia import root.

## 4. Create a safety snapshot

```bash
./bin/yesko-control update backup --json
```

Confirm the returned payload reports success and contains a snapshot path inside the configured snapshot root.

## 5. Check compatibility

```bash
./bin/yesko-control update check --json
```

Stop if compatibility reports an error. Do not force installation around a failed preflight.

## 6. Apply the integration

A C compiler is required because this builds the fixed-command authentication broker.

```bash
./bin/yesko-control update reapply --json
```

This performs the project-owned integration only:

- copies `qml/yesko` into the configured Caelestia modules directory;
- inserts/refreshes marked YESKO blocks in Caelestia and Hyprland configuration;
- compiles `libexec/yesko-auth-broker` with restrictive local permissions;
- creates `~/.local/bin/yesko-control` when that path is absent or already a symlink;
- verifies the integration.

It does not silently replace an unrelated existing regular file at `~/.local/bin/yesko-control`.

## 7. Reload the shell/session safely

Use the normal Caelestia/Quickshell reload method for the user's setup. Do not kill an update or rollback operation mid-write.

Then press:

```text
Super+Y
```

## 8. Validate live behavior

Complete every item in:

`docs/yesko-ui/LIVE_VALIDATION_CHECKLIST.md`

Start with read-only status pages. Test privileged/destructive operations only after confirming snapshots and paths.

## 9. Reapply after a Caelestia update

```bash
./bin/yesko-control update reapply --json
```

For a full managed update through the CLI, use the authenticated UI flow or the documented JSON-lines command. Do not pass a password in command arguments or environment variables.

## 10. Rollback

Prefer the Maintenance UI because it shows the selected snapshot and confirmation context. CLI rollback supports a selected snapshot:

```bash
./bin/yesko-control update rollback --snapshot /configured/snapshot/root/TIMESTAMP --json
```

The backend verifies that the snapshot is inside the configured root and complete. It creates a new safety snapshot of the current state before restoration. Never use an untrusted snapshot path.
