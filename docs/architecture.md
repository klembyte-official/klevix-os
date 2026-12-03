# Architecture

## One image, two roles

The ISO holds a single squashfs image built by live-build. It serves as:

1. **The installer environment.** The ISO boots the image with live-boot to
   `multi-user.target` (no display manager, no live desktop). The
   `klevix-installer` service owns tty1; it only runs when the kernel command
   line has `klevix.installer`, which only the ISO's boot menu sets.
2. **The system that gets installed.** The installer unpacks the same image
   onto Btrfs subvolumes and then purges the packages in
   `/usr/share/klevix/live-only.list` (live-boot, the installer, its Python
   dependencies) from the target.

This keeps the ISO to one copy of the system, makes the install a file copy
(fast: the < 10 min budget), and means what was tested in the ISO is exactly
what gets installed.

## Build pipeline

```
packages/*        --build/packages.sh-->  out/debs/*.deb
out/debs          --build/repo.sh------>  out/apt/ (signed index + pool)
out/debs + lists  --build/iso/build.sh->  out/iso/klevix-<ver>-<YY.MM>-amd64.iso
out/iso           --build/release/*---->  .sha256, .sig, GitHub Release, apt on Pages
```

- `system/package-lists/*.list` decide what is in the image.
- Own packages enter the image through live-build's local package
  repository (`config/packages.chroot`), so the ISO build never depends on the
  published apt repository.
- Installed systems update own packages from the published repository
  (`klevix-base` ships the apt source; `klevix-archive-keyring` the key).

## Boot chain

UEFI: firmware → Debian's signed shim → Debian's signed GRUB → Debian's
signed kernel. BIOS: GRUB (i386-pc). The ISO is hybrid (`iso-hybrid`), so it
boots from optical media and from a USB stick written with `dd` or a USB
writer.

## Versioning

`build/version.env` holds the milestone (`1.0-alpha1`) and codename (`Spark`).
The build stamp is the year and month of the commit (`26.12`), shown as
`1.0-alpha1 (26.12)`. Debian package versions use `1.0~alpha1+26.12` so that
pre-releases sort before the final release.

## Where future parts go

| Part | Path | Package |
| --- | --- | --- |
| Text installer | `installer/` | `klevix-installer` |
| System tuning, units, sysctl | `system/` | `klevix-base` (split into `klevix-tuning` if it grows) |
| `klevix` CLI | `cli/` | `klevix-cli` |
| Plasma look-and-feel, KWin, SDDM, Plymouth, GRUB theme | `desktop/` | `klevix-theme`, `klevix-plymouth`, `klevix-grub-theme` |
| Start menu plasmoid | `desktop/startmenu/` | `klevix-startmenu` |
| Klevix Center, Settings, Welcome (Explorer later) | `apps/<name>/`, shared `apps/klevix-ui/` | `klevix-apps` source, one binary package each |
