# Package lists

One image serves both the installer and the installed system: the ISO boots
the image to a text console (no live desktop), the installer unpacks the same
image to Btrfs and then purges the `live.list` packages from the target.

| List | Contents | Added in |
| --- | --- | --- |
| `base.list` | Kernel, boot chain, storage, core userland, network | Phase 1 |
| `live.list` | live-boot and the installer; purged on install | Phase 1 |
| `desktop.list` | KDE Plasma 6 (Wayland), Klevix theme and shell | Phase 4 |

Lines starting with `#` are comments.
