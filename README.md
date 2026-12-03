# Klevix

Klevix is a Linux distribution by Klembyte: Debian stable underneath, KDE
Plasma 6 on Wayland on top, with its own Windows-familiar look. It aims to beat
Windows 11 on speed, looks, stability and gaming.

Website: https://klevix.klembyte.com

This repository is the operating system itself: the ISO build, the installer,
the system configuration, the desktop look, the own apps and the `klevix`
command-line tool.

## Status

Working towards `1.0-alpha1`. See `docs/roadmap.md` for what each phase adds.

## Layout

| Path | Contents |
| --- | --- |
| `build/` | Build container, package and apt repository scripts, ISO build (live-build), release scripts |
| `packages/` | Debian packaging for Klevix components (`klevix-base`, `klevix-archive-keyring`, `klevix-installer`, ...) |
| `installer/` | Text installer (Python + Textual) |
| `system/` | Package lists, system configuration, systemd units, tuning |
| `desktop/` | Branding assets, Plasma theme, KWin configuration, SDDM, Plymouth, GRUB |
| `apps/` | Own Qt 6 / QML apps: Klevix Center, Settings, Explorer, Welcome |
| `cli/` | The `klevix` command-line tool |
| `tests/` | QEMU boot tests and the performance budget harness |
| `docs/` | Developer documentation |

## Building

Everything builds in a Debian container, the same one CI uses:

```sh
build/container.sh make iso
```

On Windows, use Docker Desktop with the WSL2 backend; see `docs/building.md`.
The ISO lands in `out/iso/`.

## Performance budget

Every build is measured, and a build over budget does not merge:

| Metric | Limit |
| --- | --- |
| Idle RAM right after the desktop loads | < 600 MB |
| Boot to desktop on NVMe | < 5 s |
| Install time | < 10 min |

## Contributing

See `CONTRIBUTING.md`. Commits follow Conventional Commits; branches are
`main`, `develop` and `feature/*`.

## Licence

Klevix is free software under the GNU General Public License, version 3 or
later. See `LICENSE`. Third-party components and their licences are listed in
`THIRD_PARTY.md`.

Copyright (C) 2026 Klembyte
