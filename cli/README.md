# klevix CLI

The `klevix` command (phase 3): `update`, `rollback`, `doctor`, `install`, `theme`,
`profile`, `migrate` (bring files, bookmarks and the wallpaper over from
Windows: `klevix migrate scan`, `klevix migrate copy --device /dev/sda3 --user Anna`
or `--source-dir /media/usb/backup`). Designed to be called by Klevix Center as well as by people:
every command has a `--json` output mode and stable exit codes.
