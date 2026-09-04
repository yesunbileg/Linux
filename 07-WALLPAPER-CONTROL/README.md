# WALLPAPER-CONTROL

This feature owns the update-safe Caelestia wallpaper picker integration:
smooth scroll/wrap and live-video tiles. It never
modifies `/etc/xdg/quickshell/caelestia` directly: apply rebuilds a user-local
tree, installs a symlinked controller, and keeps rollback snapshots as inert compressed payloads. Archived symlinks are never left as live filesystem links; they exist only inside the payload and are recreated during an explicit restore.

```bash
caelestia-reapply-wallpaper-loop --status
caelestia-reapply-wallpaper-loop --check
caelestia-reapply-wallpaper-loop --apply
caelestia-reapply-wallpaper-loop --show-backups
caelestia-reapply-wallpaper-loop --restore
```

Run `--check` after every Caelestia update and never force an incompatible
patch. `--apply` installs the local QML tree and links
`~/.local/bin/caelestia-live-wallpaper` back to this feature source.

## Live wallpapers

Put `.mp4`, `.webm`, `.mkv`, or `.mov` files directly in the same Caelestia
wallpaper folder as your static images. On this machine that is
`/mnt/work/MEDIA/IMAGES/Wallpapers/`. Use a same-name `.jpg` file as the picker
thumbnail, for example:

```text
/mnt/work/MEDIA/IMAGES/Wallpapers/ocean-loop.mp4
/mnt/work/MEDIA/IMAGES/Wallpapers/ocean-loop.jpg
```

In the launcher, type `>wallpaper`. Static and `LIVE ·` video tiles appear in
one alphabetically sorted list; thumbnail sidecars are hidden from that list.
Scrolling onto a live tile replaces the same preview surface used by static
wallpapers with a muted, looping video. Moving to another tile removes the old
preview before showing the next one—there is no persistent image/video overlay.
Selecting a live tile saves it as the current live wallpaper. Caelestia's own
single background surface then plays the muted loop; it does not create a
separate `mpvpaper`/Wayland layer. Selecting a static tile clears the live
selection. The current live selection is remembered in
`~/.local/state/caelestia/live-wallpaper/path.txt`, so restarting Caelestia
restores it through that same background surface.

Run `--check` after every Caelestia update. Wheel/touchpad scrolling, first and
last wrap, video selection, and static-video switching require a physical test.
