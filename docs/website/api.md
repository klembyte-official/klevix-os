# Klevix REST API v1

Base URL: `https://klevix.klembyte.com/api/v1`. JSON only, UTF-8. Timestamps are ISO 8601 in
UTC (`2026-12-02T18:30:00Z`). CORS is off.

## Errors

Every non-2xx response:

```json
{ "error": { "code": "not_found", "message": "No such app", "details": {} } }
```

| HTTP | code | When |
| --- | --- | --- |
| 400 | `bad_request` | Malformed input (bad cursor, limit) |
| 400 | `authorization_pending`, `slow_down`, `access_denied`, `expired_token` | Device-code polling |
| 401 | `unauthorized` | Missing, wrong, revoked or expired token |
| 403 | `forbidden` | Token lacks the scope |
| 404 | `not_found` | |
| 422 | `validation_failed` | `message` is human-readable; `details.fields` per field |
| 429 | `rate_limited` | With `Retry-After` (seconds) |
| 500 | `internal` | |
| 503 | `maintenance` | Maintenance mode, with `Retry-After` |

## Authentication

`Authorization: Bearer <token>`. Only `sha256(token)` is stored. Scopes:

| Scope | Who | Created by |
| --- | --- | --- |
| `bot` | The Discord bot | Admin → API tokens |
| `device` | One Klevix PC (signed-in user) | Device-code login below |
| `developer` | Reserved for developer tooling | Admin → API tokens |

## Discord bot

Implemented exactly as [`docs/discord-bot/api-contract.md`](discord-bot/api-contract.md):
`GET /discord/role-sync`, `GET /discord/unlinked`, `GET /discord/user/{id}`, `GET /feed`,
`GET /releases/latest`, `GET /store/apps?query=`, `GET /store/apps/{slug}`,
`GET /docs/search?query=`, `POST /bugs`. Limit: 120 requests per minute per token.
`/feed`, `/releases/latest`, `/store/apps*` and `/docs/search` also accept `device` tokens;
team-only feed events (`store_app_under_review`) are returned only to `bot` tokens.

Check the live site against the bot's own schemas:

```bash
node tools/contract-check.mjs https://klevix.klembyte.com/api/v1 <bot token> ../klevix-discord
```

## Device-code login (Klevix Center)

1. `POST /device/code` with `{"device_name": "Luciano's desktop"}` (no token; 10 per 10 min per IP):

   ```json
   { "device_code": "…long secret…", "user_code": "BCDF-GHJK", "expires_in": 900, "interval": 5,
     "verification_uri": "https://klevix.klembyte.com/activate",
     "verification_uri_complete": "https://klevix.klembyte.com/activate?code=BCDF-GHJK" }
   ```

2. Show `user_code` and a QR code of `verification_uri_complete`. The user signs in on any
   device and approves the code at `/activate` (verified e-mail required).
3. Poll `POST /device/token` with `{"device_code": "…"}` every `interval` seconds:
   - `400 authorization_pending`: keep polling.
   - `400 slow_down` (+ `Retry-After`): wait longer.
   - `400 access_denied`: the user denied it; stop.
   - `400 expired_token`: start again at step 1.
   - `200`:

     ```json
     { "access_token": "kvx_dev_…", "token_type": "Bearer", "scope": "device",
       "user": { "id": 42, "username": "luciano", "roles": ["admin", "member"], "profile_url": "https://klevix.klembyte.com/forum/u/luciano" } }
     ```

   The token is returned once. Store it in the system keyring.
4. `GET /me` (device token): the same `user` object. `401` means the token was revoked
   (the user removed the device under Account → Klevix devices): sign out locally.
5. `POST /device/logout` (device token): revokes the token. `204`.

## Telemetry (opt-in)

`POST /telemetry`, token optional, 16 KB max, 10 per hour per IP. One row per install per
day (a second report the same day replaces the first).

```json
{ "install_id": "3f1c9a2e-8b7d-4c1e-9f00-1a2b3c4d5e6f", "klevix_version": "1.0 (27.01)",
  "hardware": { "cpu": "AMD Ryzen 5 5600", "gpu": "AMD RX 6600", "ram_gb": 16, "disk": "nvme" },
  "boot_seconds": 4.2, "idle_ram_mb": 540, "locale": "nl_NL", "lite_mode": false }
```

`install_id` is a random UUID made when the user opts in (never linked to an account).
Everything except `install_id` and `klevix_version` is free-form and stored as JSON. `204`.

## Crash reports (opt-in)

`POST /crash-reports`, token optional, 128 KB max, 30 per hour per IP.

```json
{ "klevix_version": "1.0 (27.01)", "component": "klevix-center", "error_type": "SIGSEGV",
  "message": "Segmentation fault in libfoo", "stack": "#0 0x7f… in foo () at foo.c:10\n#1 …",
  "context": { "kernel": "6.12.1", "gpu_driver": "mesa 24.2" } }
```

Required: `klevix_version`, `component`, `error_type`. Reports are grouped by signature:
sha256 of component, error type and the top 5 stack lines with addresses, line numbers and
`/home/<user>` paths removed. Response `201`:
`{ "group_id": 7, "signature": "…64 hex…" }`. Strip personal data before sending.

## Store for Klevix Center

See [`docs/api-center.md`](api-center.md): app list, details, pinned SHA256, status changes
("under review") for installed apps, install counts.
