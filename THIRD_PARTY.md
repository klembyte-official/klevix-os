# Third-party components

Klevix is licensed under GPL-3.0-or-later. Everything below ships with Klevix
or is bundled in this repository, and its licence is compatible with GPL-3.0.
Debian packages installed unmodified from the Debian archive (KDE Plasma,
KWin, SDDM, Breeze, PySide6, cage and the rest) are covered by their own
`/usr/share/doc/*/copyright` files and are not repeated here.

| Component | Where | Licence | Notes |
| --- | --- | --- | --- |
| Inter | `desktop/branding/fonts/Inter-*.woff2`; Debian `fonts-inter` | SIL OFL 1.1 | UI font. Licence: `desktop/branding/fonts/OFL-Inter.txt` |
| Space Grotesk | `desktop/branding/fonts/SpaceGrotesk-*.woff2`, installed to `/usr/share/fonts/klevix` | SIL OFL 1.1 | Display font. Licence: `desktop/branding/fonts/OFL-SpaceGrotesk.txt` |
| live-build templates | `build/iso/bootloader/` (derived) | GPL-3.0-or-later | Debian live-build |
| grub-btrfs 4.14 | `packages/grub-btrfs` (fetched at build, SHA256 pinned) | GPL-3.0 | Antynea and contributors; snapshot entries in the boot menu. Packaged without the grub-btrfsd daemon |
| Win11-icon-theme | `packages/klevix-icons` (fetched at build, commit and SHA256 pinned) | GPL-3.0 | yeyushengfan258 and contributors; installed as the "Klevix" icon theme. Chosen over Fluent-icon-theme (GPL-3.0, about 20 times larger) and Colloid (GPL-3.0, a different style) |
| KDE-Rounded-Corners 0.11.0 | `packages/klevix-kwin-rounded-corners` (fetched at build, commit and SHA256 pinned; compiled against Debian's KWin) | GPL-3.0 | Matin Lotfaliei and contributors; KWin effect that rounds all four window corners. Package pinned to the KWin minor release it was built for |
| KRdp 6.3.5 | `packages/krdp` (upstream tarball and Debian's packaging tag `debian/6.3.5-1` fetched at build, SHA256 pinned; Debian's patches plus one Klevix patch) | LGPL-2.1/3 (KDE), GPL-2.0-or-later parts; Klevix patch GPL-3.0-or-later | KDE's RDP server. The Klevix patch signs in over TLS with the user's own password (PAM) instead of NTLM, as KRdp 6.5 does; built as `krdp` 6.3.5-1+klevix so it replaces Debian's |
| WezTerm 20240203 | `build/third-party.list` (Debian 12 package, SHA256 pinned, served from the Klevix repository) | MIT | GPU terminal. Ghostty has no Debian package; WezTerm's installs cleanly on trixie |

Visual effects come from KWin itself (blur, Alt+Tab grid, overview), plus
KDE-Rounded-Corners above. The snap layouts picker (Meta+Z) is a Klevix KWin
script, `packages/klevix-shell/kwin/scripts/klevix-snap-layouts`. Any other
third-party KWin scripts or effects that are added get a row here with their
licence.
