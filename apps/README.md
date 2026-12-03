# Apps

Own Qt 6 / QML + C++ apps. One CMake project (`apps/CMakeLists.txt`) builds
them all; the Debian source package `klevix-apps` (`packages/klevix-apps`)
turns them into one binary package each.

| App | Directory | Package | Opens with |
| --- | --- | --- | --- |
| Klevix Center: home, store (Klevix store + Flathub), your apps, updates, performance and task manager, snapshots, Klevix account | `klevix-center/` | `klevix-center` | Start, the taskbar, Ctrl+Shift+Esc (`--page performance`) |
| Settings | `klevix-settings/` | `klevix-settings` | Win+I, Start |
| Welcome (first sign-in, reopen from Start) | `klevix-welcome/` | `klevix-welcome` | autostart once (`--first-run`) |
| Klevix Explorer: file manager with tabs, search, Quick Look, the trash and drives | `klevix-explorer/` | `klevix-explorer` | Start, the taskbar, folders (`inode/directory`), Ctrl+N for a new window |

## Shared design system: `klevix-ui`

`klevix-ui/` is the QML module `org.klevix.ui`, linked statically into each
app (nothing is loaded at idle):

- **Tokens** (`Theme`): brand colours, dark by default, the user's accent
  colour and lite mode, read live from the desktop (`Desktop`).
- **Components**: `AppWindow`, `SidebarShell`, `Page`, `Card`, `KButton`,
  `KSwitch`, `KTextField`, `Segmented`, `StatTile`, `Bar`, `Ring`,
  `Sparkline`, `Badge`, `AppIcon`, `Banner`, `SettingRow`, `Glow`, toasts
  through `Notifier`.
- **C++ helpers**: `Desktop` (theme, version, launching apps and settings
  pages), `Process` (runs the `klevix` CLI and parses its `--json` events;
  `startAdmin` goes through pkexec), `SystemStats` (CPU, memory, disks,
  network, processes from `/proc`, only while a page shows them), `Api` (the
  website API and the device-code sign-in; the token lives in the keyring),
  `VerifiedDownload` (downloads a store file and refuses it unless its SHA256
  matches the one the website pinned).
- **Start-up** (`runApp` in `src/appmain.*`): one process per user (a second
  start hands over to it), `--page`, `--screenshot`; paths given on the
  command line reach QML as `startArguments`. Apps with `windowPerStart`
  (the explorer) open a new window per start instead of raising the old one.

Apps never change the system themselves: they call `klevix` (see
`cli/src/klevix_cli/`), so the CLI and the apps share one implementation.

## Building and looking at them

```bash
tools/app-shots.sh klevix-center out/shots/center dark
```

builds one app and saves a PNG of every page, rendered offscreen (run it in a
Debian trixie container with the `Build-Depends` of `packages/klevix-apps`).
The package build runs the same offscreen check and fails on any QML error.
