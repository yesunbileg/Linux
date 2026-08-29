# Update safety

Before a system update, keep a backup and run:

```bash
doc --full
```

After a Caelestia update, validate the wallpaper patch before applying it:

```bash
caelestia-reapply-wallpaper-loop --check
caelestia-reapply-wallpaper-loop --apply
hyprctl configerrors
caelestia-reapply-wallpaper-loop --status
doc --full
```

The wallpaper command rebuilds from the installed package source, modifies only
the user-local Caelestia tree and preserves rollback snapshots. Never force an
incompatible patch. Wheel/touchpad wrap remains a physical validation step.
