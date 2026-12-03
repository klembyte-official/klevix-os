# Third-party components

Klevix is licensed under GPL-3.0-or-later. Everything below ships with Klevix
or is bundled in this repository, and its licence is compatible with
GPL-3.0. Debian packages installed unmodified from the Debian archive are
covered by their own `/usr/share/doc/*/copyright` files and are not repeated
here.

| Component | Where | Licence | Notes |
| --- | --- | --- | --- |
| Inter | `desktop/branding/fonts/Inter-*.woff2` | SIL OFL 1.1 | UI font. Also installed from Debian as `fonts-inter`. Licence text: `desktop/branding/fonts/OFL-Inter.txt` |
| Space Grotesk | `desktop/branding/fonts/SpaceGrotesk-*.woff2` | SIL OFL 1.1 | Display font. Licence text: `desktop/branding/fonts/OFL-SpaceGrotesk.txt` |
| live-build templates | `build/iso/bootloader/` (derived), live-build's GRUB templates at build time | GPL-3.0-or-later | Debian live-build |

Planned additions are recorded here in the change that adds them (icon set,
cursors, KWin scripts and effects, GTK theme, grub-btrfs, terminal).
