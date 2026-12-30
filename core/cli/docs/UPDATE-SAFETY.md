# Update safety

Caelestia wallpaper behavior is owned entirely by the installed stock package.
YCC does not carry or reapply a wallpaper patch or live-wallpaper controller.

The backend update flow authenticates, takes a safety snapshot, updates the
package, validates the installed stock tree, stages stock plus the YCC overlay,
then reapplies and verifies exact source/runtime contents. Stock `/etc/xdg`
files are never modified. A failed step is an error with an explicit rollback
snapshot; it is never reported as a successful update.

Standalone reapply preserves the existing local tree, restores only the six
retired wallpaper patch targets from stock, and installs the YCC overlay.
Unrelated local customizations and wallpaper media files remain untouched.
