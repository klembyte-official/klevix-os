# Klevix Center API

The store endpoints Klevix Center (the Klevix app hub) uses. JSON over HTTPS, base URL
`https://klevix.klembyte.com/api/v1/center`. Built in `app/routes/30_store.php`,
`app/Controllers/Api/Center/*` and `app/Services/Store/CenterApi.php`.

## Security rule: verify the pinned SHA256

**Klevix Center must verify the pinned SHA256 before every install and every update, and refuse
a mismatch.** Download the file from `download.url`, hash the complete file with SHA256, compare
it with `download.sha256` (lower-case hex), and install only when they are equal. On a
mismatch: delete the file, do not install, and tell the user the app could not be verified.

The website downloads every version once when it is submitted and pins the hash it computed;
the pinned hash of a version never changes after approval. Every day the website downloads live
versions again; a file that is gone or changed puts the app `under_review` (see
[status](#get-status)).

For a `.flatpakref` (`download.format` = `ref`) the hash covers the `.flatpakref` file itself;
Flatpak then verifies the repository with the GPG key inside it.

## Basics

| Item           | Value                                                                                              |
| -------------- | -------------------------------------------------------------------------------------------------- |
| Authentication | `Authorization: Bearer <device token>` (device-code login). Optional for reads, required for POST. |
| Rate limit     | 120 requests per minute per token (per IP without a token). Over it: `429` with `Retry-After`.     |
| Timestamps     | ISO 8601 UTC: `2026-12-02T18:30:00Z`                                                               |
| Errors         | `{ "error": { "code": "not_found", "message": "No such app", "details": {} } }`                    |

A token without the `device` scope gets `403 forbidden`; a wrong or revoked token `401
unauthorized` (also on read endpoints, so do not send a stale token).

Error codes: `bad_request` (400), `unauthorized` (401), `forbidden` (403), `not_found` (404),
`not_installable` (409), `validation_failed` (422), `rate_limited` (429), `internal` (500),
`maintenance` (503).

## Objects

### App (list item)

AppSummary (the same shape the Discord bot gets) plus store data:

```json
{
  "slug": "ember-notes",
  "name": "Ember Notes",
  "summary": "Fast Markdown notes.",
  "developer": { "name": "luciano", "verified": true, "profile_url": "https://klevix.klembyte.com/forum/u/luciano" },
  "version": "1.2.0",
  "icon_url": "https://example.org/ember-256.png",
  "store_url": "https://klevix.klembyte.com/store/apps/ember-notes",
  "category": { "slug": "productivity", "name": "Productivity" },
  "tags": ["markdown", "notes"],
  "rating": { "average": 4.8, "count": 51 },
  "status": "live",
  "installable": true,
  "flatpak_id": "com.klembyte.EmberNotes",
  "download": {
    "url": "https://github.com/klembyte/ember-notes/releases/download/v1.2.0/ember-notes.flatpak",
    "format": "bundle",
    "sha256": "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
    "size_bytes": 48211200
  },
  "permissions": ["network", "files:documents"],
  "install_count": 1234,
  "updated_at": "2026-11-20T10:00:00Z"
}
```

| Field          | Notes                                                                                                   |
| -------------- | ------------------------------------------------------------------------------------------------------- |
| `status`       | `live` or `under_review`. Removed apps are not listed; learn about them through `/status`.             |
| `installable`  | `false` when `under_review`: offer no install and no update; installed copies may be kept or removed. |
| `download`     | The current approved version. `format`: `bundle` (`.flatpak`) or `ref` (`.flatpakref`).                |
| `sha256`       | Pinned SHA256 (64 lower-case hex). **Verify before installing.**                                       |
| `size_bytes`   | Size measured by the website's download check, or `null`.                                              |
| `rating`       | `average` is rounded to one decimal, `null` when `count` is 0.                                         |
| `permissions`  | Keys from the fixed vocabulary below; show them before installing.                                      |
| `developer`    | `profile_url` is `null` for a deleted account.                                                         |

Permission vocabulary: `network`, `files:home`, `files:host`, `files:documents`,
`files:downloads`, `files:music`, `files:pictures`, `files:videos`, `files:removable`, `audio`,
`microphone`, `camera`, `devices`, `gpu`, `bluetooth`, `display`, `notifications`, `background`,
`autostart`, `secrets`, `location`, `printing`, `session-bus`, `system-bus`. Human-readable
labels and explanations are in `lang/en/store.php` (`permissions`). Treat an unknown key as
"other access" and show it, never hide it.

## Endpoints

### `GET /apps`

Query parameters (all optional):

| Name       | Default | Notes                                                       |
| ---------- | ------- | ----------------------------------------------------------- |
| `page`     | 1       | 1–10000                                                     |
| `per_page` | 50      | 1–100                                                       |
| `category` |         | One of the category slugs (see below); unknown slug → `400` |
| `q`        |         | Searches slug, name, summary and Flatpak app id             |

Categories: `productivity`, `development`, `games`, `graphics`, `audio-video`, `internet`,
`communication`, `education`, `utilities`, `system`, `office`, `science`.

```json
{
  "data": [App, …],
  "meta": { "page": 1, "per_page": 50, "total": 132, "pages": 3 }
}
```

Sorted by name. Only apps with an approved version and status `live` or `under_review`.

### `GET /apps/{slug}`

One app: the list item plus details and every published version (newest first). `404
not_found` when there is no such app, or it is not live / under review.

```json
{
  "slug": "ember-notes",
  "…": "all fields of the list item",
  "description_md": "# Ember Notes\n\nMarkdown description…",
  "homepage_url": "https://example.org/ember or null",
  "source_url": "https://github.com/klembyte/ember-notes or null",
  "screenshots": ["https://example.org/shot-1.png"],
  "versions": [
    {
      "version": "1.2.0",
      "changelog_md": "- Faster search\n- Dark icons",
      "download": {
        "url": "https://github.com/klembyte/ember-notes/releases/download/v1.2.0/ember-notes.flatpak",
        "format": "bundle",
        "sha256": "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08",
        "size_bytes": 48211200
      },
      "permissions": ["network", "files:documents"],
      "current": true,
      "released_at": "2026-11-20T10:00:00Z"
    }
  ]
}
```

Older versions (`current: false`) are listed for the changelog and for rollbacks; their
`sha256` is pinned the same way. Markdown is untrusted text: render it without raw HTML.

### `GET /status`

Status changes of published apps, with cursor pagination exactly like the bot feeds:

```
GET /status?since=<cursor>&limit=50
```

```json
{
  "data": [
    {
      "id": 31,
      "slug": "ember-notes",
      "flatpak_id": "com.klembyte.EmberNotes",
      "version": "1.2.0",
      "status": "under_review",
      "reason": "file_missing",
      "created_at": "2026-12-02T03:10:00Z"
    }
  ],
  "next_cursor": "c_31",
  "has_more": false
}
```

- `since` omitted: from the beginning. `since=now`: no items, only the current cursor (use it
  on first start so you do not process the whole history).
- `next_cursor` is always present and non-empty (also when `data` is empty: then it is the
  cursor you sent). It is opaque (`c_<n>`); store it and send it back. An invalid cursor gives
  `400 bad_request`.
- Oldest first. `limit` defaults to 50, maximum 100. `has_more: true` means call again right
  away with `next_cursor`.

| `status`       | Meaning for Klevix Center                                                                                                                                                       |
| -------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `under_review` | The team is checking the app. No new installs and no updates. Tell users who have it: "This app is under review and gets no updates for now. You can keep it or uninstall it." |
| `restored`     | The app is live again; installs and updates resume.                                                                                                                             |
| `removed`      | The app left the store. Tell users who have it; offer to uninstall. It gets no updates any more.                                                                                |

`reason`: `file_missing` (the download is gone or its SHA256 changed), `reported` (users
reported it), `staff`, `new_version` (restored because a new version was approved),
`account_deleted` (the developer deleted their account).

Match installed apps by `flatpak_id` (stable) rather than `slug`.

### `POST /installs`

Install statistics. **Device token required** (`401` without one, `403` without the `device`
scope).

```json
{ "slug": "ember-notes", "version": "1.2.0", "event": "install" }
```

| Field     | Rules                                                     |
| --------- | --------------------------------------------------------- |
| `slug`    | An app slug                                               |
| `version` | The version now installed (for `uninstall`: the last one) |
| `event`   | `install`, `update` or `uninstall`                        |

Response `200`:

```json
{ "recorded": true, "changed": true }
```

- One record per device token and app, so repeating a call is harmless (`changed: false`).
  Re-installing after an uninstall counts as installed again, not as a new device.
- `install` / `update` of an app that is not `live` → `409 not_installable` with
  `details.status`. `uninstall` is accepted for `live`, `under_review` and `removed` apps.
- Unknown app → `404 not_found`. Bad input → `422 validation_failed` with `details.fields`.

Send the event after the operation succeeded. Do not send anything else about the device or
the user.
