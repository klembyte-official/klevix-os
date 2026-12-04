# What is built, and what the beta still needs

The alpha ships the installer, the tuned base system, updates with snapshots
and rollback, the Klevix desktop look, the own start menu and quick settings,
and now also the first versions of Klevix Center, Settings and Welcome
(`apps/`, see `apps/README.md`). The beta turns it into a system for daily use
without a terminal. Website endpoints are in `docs/website/` (`api.md`,
`api-center.md`); the base URL is `https://klevix.klembyte.com/api/v1`.

## 1. Klevix Center (Qt 6 / QML + C++)

One app, pages loaded only when opened (RAM budget). It calls the `klevix`
CLI with `--json` for everything that changes the system, so the CLI and the
app share one implementation and one set of tests.

| Module | Built | Still open for the beta | Uses |
| --- | --- | --- | --- |
| Home | Device, updates, live CPU and memory, storage, snapshots, quick actions, popular apps | Health warnings from `klevix doctor` (failed units) | CLI, `/proc` |
| Updates | Check, install with live steps, snapshot first, never a forced restart, daily check (`klevix-update-check.timer`) with a notification, notify or automatic (`klevix update --mode`) | Firmware via fwupd | `klevix update --json`, `--check`, `--status` |
| Performance | Live CPU per thread, memory and zram, network, disks, temperature, power profile, task manager with End task (Ctrl+Shift+Esc) | GPU load, startup apps with impact | `/proc`, `/sys`, `klevix profile` |
| Store | Klevix store (verified downloads, status feed, install reports) and Flathub (popular, categories, search, details, permissions) | apt packages in the same list | `GET /center/apps`, `/center/apps/{slug}`, `/center/status`, `POST /center/installs`, Flathub API v2 |
| Your apps | Installed Flatpaks, open and remove, store updates (verified), under-review and removed notices | | `flatpak`, `/center/status` |
| Snapshots | List and go back | Create one by hand, compare two | `klevix rollback --json` |
| Account | Device-code sign-in with QR code, roles, sign out (token in the keyring) | | `/device/*`, `/me` |
| Backup (v1) | | Files and settings to USB, NAS or cloud | |
| Migration (v1) | Move from Windows, in Settings and Welcome: files, bookmarks and wallpaper (see section 2) | Browser passwords and history, app settings | `klevix migrate` |

**Store safety rule (holds for every install and update):** download the
file, compute its SHA256 and compare it with the `sha256` pinned by the
website; refuse on mismatch (`VerifiedDownload`). Klevix Center follows
`GET /center/status` and tells users of an app that turned "Under review":
"This app gets no more updates. Keep it or uninstall it." Installs, updates
and uninstalls are reported with `POST /center/installs` when signed in.

## 2. Settings app

Built: System, Appearance (dark/light, accent, lite mode), Display, Sound,
Bluetooth, Network and firewall (SSH switch), Remote desktop (wraps
`klevix remote-desktop`, allowed internet addresses, headless mode, the
sign-in with your own password through the Klevix build of KRdp: NLA for
Windows' Remote Desktop Connection, which asks for a password only then (the
NT hash of your password, kept by a PAM hook at your next sign-in here while
remote desktop is on), TLS with PAM for other RDP apps; no prompt on the
computer's screen, a connection log; tested end to end in CI with an RDP
client), Power,
Apps, Accounts, Privacy (telemetry and crash reports, both off by default),
Updates (notify or automatic), Accessibility and About, with search across
pages. KDE System Settings stays for expert options.

Move from Windows (`klevix migrate scan|copy`): finds Windows drives (NTFS;
BitLocker drives are reported as locked) and, per Windows user, Desktop,
Documents, Downloads, Pictures, Music and Videos (also the OneDrive copies),
browser bookmarks (Chrome, Edge, Brave, Vivaldi, Firefox) and the wallpaper;
a backup or USB drive folder works the same way. The Windows drive is mounted
read-only (`ntfs3`, else `ntfs-3g`) and never written; a drive Windows left
hibernated (Fast Startup) gets a clear message. The copy runs as the user,
into their XDG folders: nothing is overwritten (a different file becomes
"name (2).ext"), identical files are skipped so a second run resumes, links
are never followed, and Cancel stops cleanly. Bookmarks become one
`bookmarks.html` per browser profile in Documents/Imported bookmarks; the
wallpaper goes to Pictures/Wallpapers and is set as the desktop background.
Nothing is sent anywhere.

Still open: the tester update channel (needs the `stable`/`testing` split,
section 7), App permissions as Klevix switches instead of the KDE page.

## 3. File Explorer

Built: Klevix Explorer (`apps/klevix-explorer`), the default for folders and
Win+E: places and drives in the sidebar, tabs, grid and list views with
thumbnails, instant and recursive search, copy and move with progress, the
trash, Quick Look on Space, drag and drop. Dolphin stays installed for
expert use.

Still open: split view, SMB/NAS plug and play, cloud folders (Google Drive,
OneDrive, Nextcloud), an idle-only search index.

## 4. Welcome app (first sign-in)

Built: intro animation, dark or light and the accent colour, popular apps
from Flathub, privacy choices (all off unless turned on), the optional Klevix
account, a short tour of the shortcuts, and "Coming from Windows?" when there is a
Windows drive (it opens Move from Windows in Settings). Opens once
(`--first-run`) and from the start menu.

Still open: "What's new" after big updates.

**Telemetry and crash reports, opt-in only** (`klevix privacy`, sent daily by
`klevix-telemetry.timer`, which does nothing while both are off):
- `POST /telemetry` at most once a day, with a random `install_id` created at
  opt-in and deleted at opt-out. Payload: `klevix_version`, hardware summary,
  `boot_seconds`, memory in use, locale, `lite_mode`.
- `POST /crash-reports` for crashes of Klevix apps and the desktop shell
  (`systemd-coredump`), with home paths, user names, IPs and host names
  removed first.

## 5. Installer and boot

- **Dual-boot next to Windows:** `DualBootLayout` in
  `installer/src/klevix_installer/storage.py` (shrink NTFS, reuse the ESP,
  enable os-prober), plus the screen behind "Install next to Windows".
- **Manual partitioning** behind "Advanced": `ManualLayout`.
- Snapshot boot after a kernel update: boot entries for old snapshots use the
  current kernel; `klevix rollback` already restores matching modules, the
  boot menu should do the same.
- Hardware test runs on real machines (GPU, 144 Hz, NVMe boot time) every month.

## 6. Desktop polish

Built since the alpha: 14 px rounded window corners (KDE-Rounded-Corners,
`klevix-kwin-rounded-corners`, rebuilt for each KWin release), snap layouts
on Win+Z and when the pointer rests on the maximise button
(`klevix-snap-layouts` KWin script; the button position follows the Breeze
title bar), a new wallpaper and login screen, and a one-time move of existing
users to the Klevix desktop layout after an update.

Still open:
- Start menu: folders by dropping one pinned app on another; a full-screen
  launcher layout.
- Flatpak apps themed: install the Breeze GTK theme from Flathub on first boot.
- Translations: Qt `.ts` files for the QML apps, gettext for the installer
  and CLI.

## 7. Release process

- Channels: the apt repository now follows `main` (every commit is a newer
  `1.0~alpha1+YY.MM.N`). For the beta, split into `stable` and `testing`
  suites; the `tester` role sees the testing channel.
- The budget gate (`tests/budget`) runs on every build; record real-hardware
  numbers in `docs/measurements.md`. The budget run also saves screenshots of
  the desktop, the start menu, quick settings, Klevix Center and Settings.
