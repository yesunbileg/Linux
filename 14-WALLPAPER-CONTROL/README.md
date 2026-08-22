# WALLPAPER-CONTROL

Caelestia wallpaper picker-ийн mouse wheel/circular navigation болон
`13-CAELESTIA-CONTROL`-ийн floating lyrics өөрчлөлтийг update-safe local override
хэлбэрээр хамтад нь хэрэглэнэ.

## Ownership

Source command:
    bin/caelestia-reapply-wallpaper-loop

Patch:
    patches/caelestia-wallpaper-scroll-loop.patch

Нэмэлт owned patch:
    ../13-CAELESTIA-CONTROL/patches/caelestia-floating-lyrics.patch

Installed command:
    ~/.local/bin/caelestia-reapply-wallpaper-loop

Active local shell:
    ~/.config/quickshell/caelestia

Rollback archive:
    /mnt/work/ARCHIVE/projects/active/TERMINAL-DASHBOARD/14-WALLPAPER-CONTROL/rollback-snapshots/

Package-owned /etc/xdg/quickshell/caelestia файлыг шууд өөрчлөхгүй.

## Commands

    caelestia-reapply-wallpaper-loop --status
    caelestia-reapply-wallpaper-loop --check
    caelestia-reapply-wallpaper-loop --apply
    caelestia-reapply-wallpaper-loop --show-backups
    caelestia-reapply-wallpaper-loop --restore

## Update workflow

    doc --full
    sudo pacman -Syu
    caelestia-reapply-wallpaper-loop --check
    caelestia-reapply-wallpaper-loop --apply
    doc --full

Compatibility check бүтэлгүйтвэл patch-ийг хүчээр хэрэглэхгүй.

Бодит wheel, touchpad scroll болон first/last wrap нь physical test шаарддаг.
