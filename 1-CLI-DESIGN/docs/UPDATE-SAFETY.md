# Update Safety

## Before updating

Run the full read-only health check and retain its result:

    doc --full

## System update

    sudo pacman -Syu

## After a Caelestia update

First run the read-only compatibility check:

    caelestia-reapply-wallpaper-loop --check

Continue only when the result contains `COMPATIBLE`:

    caelestia-reapply-wallpaper-loop --apply

Then verify the system:

    hyprctl configerrors
    caelestia-reapply-wallpaper-loop --status
    doc --full

The apply action rebuilds from the currently installed package source, applies
both the wallpaper and floating-lyrics patches, and does not modify
`/etc/xdg/quickshell/caelestia`.

The previous local shell is archived under:

    /mnt/work/ARCHIVE/projects/active/TERMINAL-DASHBOARD/14-WALLPAPER-CONTROL/rollback-snapshots/

When compatibility fails, keep the current local shell. Update and test the
project-owned patch instead of forcing it.

Wheel/touchpad wallpaper scrolling and `Lyrics` drag/drop remain physical tests
after automated checks pass.
