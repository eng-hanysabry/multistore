# Deployment runbook (IP-3)

Spec: 9.1, 9.1.1, 10.3, 10.6, 10.7. Free tools only, no card.

## Host: Vercel Hobby (spec 10.6a), no card
The API is one Vercel Function from the `api/` folder (Root Directory `api`, region fra1, set in `api/vercel.json`). Render Free asked for a card, so `render.yaml` was removed.

## Environment (Vercel project, Production)
| Variable | Value |
|---|---|
| DATABASE_URL | `multistore_app` through the Supabase transaction pooler, with `?pgbouncer=true&connection_limit=3` |
| JWT_SECRET | random, 32+ characters |
| NODE_ENV | production |
| OUTBOX_MODE | `sweep` (no background loop on a serverless host) |
| CRON_SECRET | random, 32+ characters; the same value is the GitHub secret below |
| GMAIL_CLIENT_ID, GMAIL_CLIENT_SECRET | OAuth client of the dedicated account (Desktop app type) |
| GMAIL_REFRESH_TOKEN | from `npm run gmail:authorize` |
| GMAIL_ALLOWED_ACCOUNT | the dedicated Gmail address |
| AUTH_RATE_LIMIT_TRUSTED_PROXY | `none` or `vercel`; **required in Production**, see below |
| PUBLIC_CATALOG_TRUSTED_PROXY | `none` or `vercel`; the auth limiter inherits it when the auth variable is unset |
Gmail variables are all-or-none. Without them the API runs and `/health/ready` reports mail `DEGRADED: not_configured`.

## Trusted proxy for rate limiting (required in Production)
Two variables, both parsed in `api/src/common/config/app-config.ts`, decide which forwarded header a rate limiter may trust for the client IP:

| Variable | Accepted values | Meaning |
|---|---|---|
| `PUBLIC_CATALOG_TRUSTED_PROXY` | `none` or `vercel` (default `none`) | The public catalog limiter's answer about the edge. |
| `AUTH_RATE_LIMIT_TRUSTED_PROXY` | `none` or `vercel` | The auth limiter's answer. When it is unset it inherits `PUBLIC_CATALOG_TRUSTED_PROXY`, so one deployment cannot hold two different answers. |

Any other value is a startup error.

- `none` trusts only the socket address and ignores every client-sent forwarded header. Use it when the origin is reachable directly, or behind a proxy that does not overwrite the headers a client can send.
- `vercel` trusts only the leftmost entry of `x-vercel-forwarded-for`, because Vercel overwrites that header at its edge with the client it observed. `x-forwarded-for` is never read. Use it only while the origin cannot be reached except through Vercel.

Operational consequences: `vercel` on a host that does not overwrite the header lets a caller pick its own IP bucket by sending that header; `none` behind a proxy that does not preserve the client address collapses every client onto the proxy's socket IP, so the per-IP bucket becomes one shared bucket (the per-identity buckets still apply). Neither choice affects the identity buckets.

With `NODE_ENV=production` the API refuses to start unless at least one of the two variables is set explicitly. That check validates that a stated assumption exists; it does not prove the edge behaves as claimed, which code cannot establish. **NOT VERIFIED:** the values configured on the Vercel project were not read while writing this runbook. The deployment owner must confirm that the project sets one of these variables and that the value matches how the origin is actually reached.

## Scheduled retry (GitHub Actions)
`.github/workflows/outbox-sweep.yml` calls `POST $API_BASE_URL/internal/outbox/drain` with `Authorization: Bearer $CRON_SECRET`. Repository secrets: `API_BASE_URL` (the Vercel production URL, no trailing slash) and `CRON_SECRET`.

The cron asks for every 5 minutes, but GitHub throttles scheduled workflows. Observed through the public Actions API on 9 Dec 2026: 32 scheduled runs since 26 Nov, every one successful, with gaps from 4.7 h to 26 h and a median of 8.7 h. The sweep is the retry net; the real delivery path is the attempt made right after `queue()`, which works in the same function call. Evidence: `docs/backend/DI1_OUTBOX_SWEEP_OBSERVABILITY.md`.

Each run writes a job summary with one of five states:

| State | Meaning | Run result |
|---|---|---|
| `NOT_CONFIGURED` | one or both secrets are missing; no request was sent | success (unchanged behaviour) |
| `SUCCEEDED` | HTTP 200 and the body carried `sent` and `passes` | success |
| `INVALID_RESPONSE` | HTTP 200 but the body carried no counts | success, with a warning annotation |
| `FAILED` | any non-200 answer | failure |
| `REQUEST_FAILED` | curl did not complete (DNS, TLS, timeout) | failure |

The summary shows the HTTP status, the messages sent, the worker passes, and whether the request was actually executed. The response body, the secret and the Authorization header are never printed.

A green run proves only that the endpoint answered. It does not prove delivery: `sent` counts rows the worker handed to Gmail, and `INVALID_RESPONSE` means the drain outcome is unknown. When delivery is in question, read the `email_outbox` table and `/health/ready` (`DEGRADED: auth_failed`, `DEGRADED: daily_limit`).

## Migrations
Applied with the owner role, never by the API: `prisma/migrations/*/migration.sql` (psql or `prisma migrate deploy` with the owner URL on the session pooler or direct connection).

## One-time Gmail authorization (9.1.1)
1. Create a Desktop app OAuth client for the dedicated account. Download the client JSON.
2. On the operator's computer: `GOOGLE_CLIENT_JSON=./client_secret.json GMAIL_ALLOWED_ACCOUNT=<address> npm run gmail:authorize`.
3. Open the printed address signed in as the dedicated account. Continue past the "unverified app" notice (Path A).
4. The script accepts only the allowed account, rejects and revokes any other, writes `gmail-refresh-token.txt` (never printed), and prints the account `sub`.
Paste mode when the browser cannot reach the script: set `PASTE_FILE=/tmp/paste.txt`, run once to get the address, sign in, then save the full redirected address (it starts with `http://127.0.0.1:8765/callback`) in that file and run again.
5. Put the token in the Vercel variable `GMAIL_REFRESH_TOKEN`, delete the file, redeploy. The outbox drains by itself.

## Recovery from `invalid_grant` (9.1)
Mail shows `DEGRADED: auth_failed` in `/health/ready`. Pending mail stays in `email_outbox`. Repeat the authorization above, replace the variable, redeploy.

## Health
Vercel Hobby has no health-check path setting. `/health/live` (200 when the function answers) and `/health/ready` (503 when the database is down) are checked from outside. Readiness caches for 5 s.
