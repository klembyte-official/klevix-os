# What the Klevix OS project needs to know about the website

The website (`https://klevix.klembyte.com`, this repository) is the backend for Klevix
Center and the OS. Full endpoint details: [`api.md`](api.md) and [`api-center.md`](api-center.md).

## Signing in: device-code login

Klevix Center never asks for a password. It calls `POST /api/v1/device/code`, shows the
`user_code` (`ABCD-EFGH`, letters only, no vowels) and a QR code of
`verification_uri_complete`, and polls `POST /api/v1/device/token` every `interval` (5) seconds
until it gets a Bearer token with scope `device`. Codes expire after 15 minutes. Store the
token in the system keyring (libsecret/KWallet). A `401` on any call means the user removed
the device on the website: sign out locally. `POST /api/v1/device/logout` signs out.

## Telemetry and crash reports (opt-in only)

- `POST /api/v1/telemetry`: at most once a day, with a random `install_id` (UUID) created at
  opt-in and deleted at opt-out. Token optional; do not send it if the user is not signed in.
- `POST /api/v1/crash-reports`: `klevix_version`, `component`, `error_type`, `message`,
  `stack`, optional `context`. Strip home-directory paths, user names, IPs and hostnames
  before sending. The website groups reports by signature.
- Both are off by default (Master Plan: private by default). The welcome app asks.

## Store and the pinned SHA256 rule

- Apps are Flatpaks hosted by their developers on GitHub Releases, GitLab, Codeberg or
  Flathub only. The website downloads each version once at submission and **pins its
  SHA256** at approval.
- **Klevix Center must download the file, compute its SHA256 and compare it with the pinned
  value before every install and update, and refuse a mismatch.** A swapped file must never
  install.
- Store endpoints for Klevix Center live under `/api/v1/center/` (see `api-center.md`): the
  app list, app details with versions, pinned `sha256`, `download_url`, `permissions`, and
  `GET /api/v1/center/status?since=<cursor>` for status changes.
- When a developer's file disappears or changes, the app turns **Under review**. Klevix
  Center reads that from the status feed and tells users who have it installed: "This app
  gets no more updates. Keep it or uninstall it." If staff restore it, a `restored` change
  follows; if they remove it, `removed`.
- Report installs/updates/uninstalls with `POST /api/v1/center/installs` (device token) for the
  developers' statistics.
- Reviews and ratings come from the website; Klevix Center shows them read-only and links
  to the store page to write one.

## Role keys

Fixed strings, shared by the website, Discord and the OS. Names may change; keys never do:
`admin`, `moderator`, `os_developer`, `verified_developer`, `developer`, `tester`,
`support_helper`, `translator`, `donor`, `member` (`member` = a verified Klevix account).
`GET /api/v1/me` returns the signed-in user's roles (e.g. show a Tester channel option).

## Version format

Bug reports and telemetry use the version as shown in Klevix Center → About:
`1.0 (27.01)` (semver milestone + year.month build). Codenames are fire-themed:
"Klevix 1.0 Spark (27.01)". `GET /api/v1/releases/latest` returns the latest ISO release
(version, codename, build, download URL, SHA256, size, notes URL, signature URL).

## Bug reports from the OS

Use the website's bug form or a future `POST` with source `klevix_center` (the forum's
`BugReports::create()` already supports that source; an endpoint for device tokens can be
added when Klevix Center needs it). The `klevix doctor` output should be plain text, a few
lines, easy to paste.

## Links the OS can use

`/download`, `/docs`, `/docs/install/usb`, `/store`, `/store/apps/{slug}`, `/forum`,
`/forum/bugs/new`, `/account`, `/account/discord`, `/activate`, `/donate`.
