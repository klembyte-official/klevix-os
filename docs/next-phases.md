# After the alpha: what the beta needs

The alpha ships the installer, the tuned base system, updates with snapshots
and rollback, the Klevix desktop look, and the own start menu and quick
settings. The beta turns it into a system for daily use without a terminal.
Website endpoints are in `docs/website/` (`api.md`, `api-center.md`); the
base URL is `https://klevix.klembyte.com/api/v1`.

## 1. Klevix Center (Qt 6 / QML + C++)

One app, modules loaded only when opened (RAM budget). It calls the `klevix`
CLI with `--json` for everything that changes the system, so the CLI and the
app share one implementation and one set of tests.

| Module | Beta scope | Uses |
| --- | --- | --- |
| Overview | Status tiles: updates, storage, snapshots, health (`klevix doctor --json`) | CLI |
| Updates | Check, install, automatic or notify, snapshot first, "never force a restart", firmware via fwupd | `klevix update --json`, `klevix update --check`, `/var/lib/klevix/updates-pending` |
| Performance | Live CPU per core, RAM + zram, GPU and temperatures, disks, network; task manager on Ctrl+Shift+Esc; startup apps with impact; power profiles | ksystemstats sensors, `klevix profile` |
| Store | apt + Flatpak in one list, Flatpak preferred when both exist, source shown; developer apps from the website store | `GET /center/apps`, `GET /center/apps/{slug}`, `GET /center/status?since=`, `POST /center/installs` |
| Backup (v1) | Files and settings to USB, NAS or cloud | |
| Migration (v1) | Documents, browser data and wallpaper from Windows | |

**Store safety rule (must hold for every install and update):** download the
file, compute its SHA256 and compare it with the `sha256` pinned by the
website; refuse on mismatch. Follow `GET /center/status` and tell users of an
app that turned "Under review": "This app gets no more updates. Keep it or
uninstall it." Report installs, updates and uninstalls with
`POST /center/installs` (device token).

**Sign-in:** device-code login. `POST /device/code`, show `user_code` and a QR
code of `verification_uri_complete`, poll `POST /device/token` every
`interval` seconds, store the token in KWallet (libsecret). A `401` on any call
means the device was removed on the website: sign out locally.
`POST /device/logout` signs out. `GET /me` returns the roles; `tester` shows
the testing update channel.

## 2. Settings app

Ten to twelve top categories with search on top; KDE System Settings stays
for Expert options. Pages Klevix needs first: Appearance (dark/light, accent,
lite mode, `klevix theme`), Network and firewall (ufw rules as switches,
including SSH and remote desktop), App permissions (Flatpak portals),
Remote desktop (wraps `klevix remote-desktop`, adds the RDP user), Updates
(channel, automatic or notify), Privacy (telemetry and crash reports, both
off by default), About (version as `1.0 (27.01)`).

## 3. File Explorer

Own explorer, or a themed Dolphin fork first (risk table in the Master
Plan): tabs and split view, Quick Look on Space, SMB/NAS plug and play,
cloud folders (Google Drive, OneDrive, Nextcloud), idle-only search index.

## 4. Welcome app (first boot)

Theme and accent, app choice, privacy, Windows migration, optional Klevix
account (device-code login above), the 1.5 s intro animation
(`animated/klevix-intro-on-dark.svg`), a short tour; reopenable from the start
menu; "What's new" after big updates.

**Telemetry and crash reports, opt-in only:**
- `POST /telemetry` at most once a day, with a random `install_id` created at
  opt-in and deleted at opt-out; send the token only when signed in. Payload:
  `klevix_version`, hardware summary, `boot_seconds`, `idle_ram_mb`, locale,
  `lite_mode` (the budget probe already measures the last three).
- `POST /crash-reports` with `klevix_version`, `component`, `error_type`,
  `message`, `stack`; strip home paths, user names, IPs and host names first.

## 5. Installer and boot

- **Dual-boot next to Windows:** `DualBootLayout` in
  `installer/src/klevix_installer/storage.py` (shrink NTFS, reuse the ESP,
  enable os-prober), plus the screen behind "Install next to Windows".
- **Manual partitioning** behind "Advanced": `ManualLayout`.
- Snapshot boot after a kernel update: boot entries for old snapshots use the
  current kernel; `klevix rollback` already restores matching modules, the
  boot menu should do the same.
- Hardware test runs on real machines (GPU, 144 Hz, NVMe boot time) every month.

## 6. Desktop polish still open from the alpha

- Windows-11-style snap layouts when hovering the maximise button (KWin has
  quick tiling and the tile editor on Meta+T; the hover menu needs a KWin
  effect or script).
- 14 px window corners: KWin's Breeze decoration rounds only the top
  corners; a rounded-corners KWin effect (GPL) has to be built against each
  KWin release.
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
  numbers in `docs/measurements.md`.
