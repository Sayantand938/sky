# Sky — AI chat

A one-screen chat app built as a React frontend with a pure Dart + Drift backend.
You send a message; Sky replies using OpenCode Go (`deepseek-v4.1-flash`,
DeepSeek V4.1 Flash 1214) with conversation history as context. Replies support Markdown. Only
your messages render in chat bubbles — bot replies are rendered Markdown on the
canvas. Type `/new` in the composer to clear the conversation.

## Run

```bash
(cd apps/sky_web && npm install)
(cd packages/sky_core && dart pub get)
(cd packages/sky_server && dart pub get)
just          # every gate: generated files, analyze/tests, web build/lint/contract
just dev      # backend on 127.0.0.1:8080, frontend at https://sky.localhost
just gen      # after editing contract.dart or design/tokens.json
just drift    # after changing Drift tables
```

```bash
./start.sh    # backend + Vite proxy directly
```

## Release

Tagged releases (`v*`) are built and published by the GitHub Actions `Release`
workflow. Android is a direct `arm64-v8a` APK signed in the protected
`release-sky-android` environment; Linux is an unsigned x86_64 AppImage and
Windows an unsigned x64 zip, both published with checksums. Only the Android
APK is signed. See [docs/release-signing.md](docs/release-signing.md) for
signing details and [CHANGELOG.md](CHANGELOG.md) for release notes.

## Layout

- `apps/sky_web/` — React + Vite frontend.
- `apps/sky_flutter/` — Flutter desktop/mobile app embedding `sky_core` (no server).
- `packages/sky_core/` — the single backend package (domain, application,
  infrastructure, tools, Drift DB, OpenCode Go engine, typed facade `SkyBackend`).
- `packages/sky_server/` — thin shelf HTTP/SSE adapter and `bin/server.dart`.
- `design/tokens.json` — colours, font, schemes and shadows for web and Flutter.
- `contract/contract.json` — generated wire types and enum ids from the core.
- `tool/gen-tokens.mjs` — generates web tokens and Flutter `AppColors`.
- `justfile` — `just`, `just gen`, `just check-gen`, `just drift`, `just dev`.
- `start.sh` — runs `sky_server` + `apps/sky_web` for development.

With portless installed and trusted, the frontend is served at
`https://sky.localhost` (and `portless get sky` recovers it). The backend listens on
`127.0.0.1:8080` by default. If 8080 is already taken, choose another backend port:

```bash
PORT=8090 ./start.sh
```

`start.sh` refuses busy ports, waits for `/health`, exports `SKY_PROXY_PORT` so the
Vite proxy matches `PORT`, and stops both halves on Ctrl-C. Set `PORTLESS=0` to use
raw Vite on `http://localhost:5173` (override with `VITE_PORT`).

## Facade

`SkyBackend` (exported by `package:sky_core/sky_core.dart`) is the only backend
surface both apps use. Every HTTP route maps 1:1 to one method:

| Facade method | Route |
|---|---|
| `loadChat()` | `GET /api/messages` |
| `sendOnce({id, text, apiKey})` | `POST /api/messages` |
| `sendMessage({id, text, apiKey})` — `Stream<SkyChatEvent>` | `POST /api/messages/stream` |
| `clearConversation()` | `DELETE /api/messages` |
| `confirmAction(id)` / `cancelAction(id)` | `POST /api/actions/:id/confirm` / `cancel` |
| `models({apiKey})` | `GET /api/models` |
| `loadSettings()` / `patchSettings({theme})` | `GET/PATCH /api/settings` |
| `contract` / `contractLimits()` | `GET /api/contract` |
| `close()` | SIGINT/SIGTERM shutdown |

Flutter calls these methods directly over the embedded core (no HTTP); the
shelf adapter only parses requests and serialises results. `message` validation
and `SettingsService` live in `packages/sky_core/application/`.

## Environment

| Variable | Default | Meaning |
|---|---|---|
| `HOST` | `127.0.0.1` | Backend bind address (local only) |
| `PORT` | `8080` | Backend port; `start.sh` also uses it for the Vite proxy |
| `SKY_DB_FILE` | `data/sky.db` (under `packages/sky_server/`) | SQLite database file |
| `SKY_RUN_LOG` | `data/runs.log` (under `packages/sky_server/`) | Append-only per-reply stats log |
| `SKY_DOCUMENTS_DIR` | `data/documents` (under `packages/sky_server/`) | Folder of documents Sky can list, search and read |
| `OPENCODE_API_KEY` | from `opencode auth export` | OpenCode Go API key fallback when Settings has none |
| `OPENCODE_GO_BASE_URL` | `https://opencode.ai/inference/go/openai/v1` | OpenCode Go API base |
| `TZ` | host zone | Fixed zone logged at startup; timestamps are stored as ISO-8601 UTC |
| `SKY_PROXY_PORT` | `8080` | Vite's `/api` proxy target port (set by `start.sh`) |
| `PORTLESS` | `1` | Set to `0` to skip portless |
| `PORTLESS_NAME` | `sky` | Hostname label passed to portless |
| `VITE_PORT` | `5173` | Fallback Vite port when portless is off |

## API

All responses carry `Cache-Control: no-store`. Writes require
`Content-Type: application/json` (otherwise `415`); bodies are capped at 1 MiB
(`413`). A non-object or malformed body is `400` with `field: "body"`. Errors are
`{"error": "...", "field": "..."}` (field is omitted when it has no input). Only
loopback and `*.localhost` browser origins are accepted.

### `GET /health`

```json
{ "status": "ok" }
```

### `GET /api/contract`

```json
{
  "chat": {
    "idMaxLength": 128,
    "textMaxLength": 2000,
    "defaultModel": "deepseek-v4.1-flash",
    "defaultModelName": "DeepSeek V4.1 Flash 1214"
  },
  "settings": {
    "themeDefault": "system",
    "themeValues": ["system", "light", "dark"]
  }
}
```

Values come from the core contract; the web app reads them at runtime rather
than copying them into generated TypeScript.

### `GET /api/settings` and `PATCH /api/settings`

`GET` returns `{"theme": "system"|"light"|"dark"}`. `PATCH` accepts a partial
body `{"theme": "<value>"}`; an absent `theme` keeps the stored value. The
theme lives in the backend database (schema v5); client storage is only a
pre-paint cache. Unknown values are `400` with `field: "theme"`.

### `GET /api/models`

Returns the OpenCode Go chat model catalog and default model. Send an optional
`X-OpenCode-API-Key` header to use a key supplied from Settings; otherwise the
backend uses `OPENCODE_API_KEY` or the local `opencode` login.

```json
{
  "defaultModel": "deepseek-v4.1-flash",
  "models": [{ "id": "deepseek-v4.1-flash", "name": "DeepSeek V4.1 Flash 1214" }]
}
```

### `GET /api/messages`

Returns all messages in chronological order plus the SQL aggregate count:

```json
{
  "messages": [
    { "id": "uuid", "role": "user", "text": "hello", "createdAt": "2026-12-15T10:00:00.000Z" },
    { "id": "uuid-reply", "role": "bot", "text": "Hi! How can I help?", "createdAt": "2026-12-15T10:00:00.001Z" }
  ],
  "totalMessages": 2
}
```

### `POST /api/messages/stream`

Same request body, validation, idempotency and storage as `POST /api/messages`,
but responds with `text/event-stream`:

- `event: status` `{"phase":"thinking"|"tools","round":n}`
- `event: delta` `{"text":"…"}`
- `event: reset` `{}` (discard streamed text so far)
- `event: done` with the exact JSON body `POST /api/messages` returns
- `event: error` `{"error":"…","field"?: "…"}`

Idempotent replay emits only `done`. Disconnects still finish and store the
exchange.

### `POST /api/messages`

Request:
`{"id": "<client-generated id, max 128 trimmed chars>", "text": "<max 2000 char message>", "apiKey"?: "<optional>"}`

```json
{
  "userMessage": { "id": "uuid", "role": "user", "text": "hello", "createdAt": "..." },
  "replyMessage": { "id": "uuid-reply", "role": "bot", "text": "Hi! How can I help?", "createdAt": "..." },
  "totalMessages": 2
}
```

- `201` on success, and also on an idempotent repeat of the same `id` (returns the
  saved exchange without inserting duplicates).
- `400` with `field: "id"` for an empty/untrimmed/overlong id; `field: "text"`
  for an empty/whitespace-only or overlong message.
- The backend sends the recent conversation to OpenCode Go for the reply and stores
  both messages (plus any parked actions) atomically. Provider failures return
  `502` and store nothing.
- Bot messages include `actions: [{id, summary, status, expiresAt}]` when a
  destructive op was parked (statuses: pending, confirmed, cancelled, expired,
  failed).
- `404` for unknown routes, `403` for non-local origins.

### `POST /api/actions/{id}/confirm` and `POST /api/actions/{id}/cancel`

JSON body `{}`. Confirm executes a parked destructive op (idempotent once
confirmed), appends a bot message and returns
`{"action": {...}, "message": {...}, "totalMessages": n}`. Errors: `404`
unknown, `410` expired, `409` cancelled/failed/non-destructive. Cancel marks a
pending action cancelled, appends `Cancelled.`, and is idempotent.

## Assistant tools

Sky runs a bounded tool-calling loop (up to 6
tool-enabled rounds, 12 tool calls per reply, then a forced final no-tools
answer). The forced-final call omits the tool schemas and adds a short nudge to
answer from gathered data, so the model cannot emit tool markup there. Reads
execute concurrently, writes are barriers, and destructive calls are parked for
button confirmation instead of running (repeated identical destructive calls in
one run reuse the same parked action). Writes-only turns with no model text
return a deterministic receipt without another model call; if the model wrote
text alongside the calls, the loop continues. Tool results are capped at 16000
characters per result and 80000 characters accumulated per reply as a hard stop;
oversized query_data results drop whole rows instead of cutting JSON mid-value.
Six consolidated tools are injected:

- **`finance`** (SQLite `transactions`, INR only, integer paise): ops
  `record_expense`, `record_income`, `update`, `delete`, `restore`, `list`,
  `balance`, `summarize` (groupBy category/person/place/method/month/day; UTC
  buckets). Fields: `amountMinor`, `category`, `person`, `place`, `method`,
  `description`, `tags`, `occurredAt`. Soft delete; view
  `active_transactions` excludes deleted rows.
- **`timer`** (SQLite `sessions`): ops `start`, `stop`, `update`, `list`,
  `delete`. One active session at a time; timestamps are ISO-8601 UTC.
- **`documents`** (`SKY_DOCUMENTS_DIR`): ops `list`, `search`, `read`
  (reads are capped at 7000 characters per call; use `offset`/`nextOffset`
  for more).
- **`query_data`** and **`describe_schema`**: read-only SQL analysis (separate
  read-only SQLite connection, single `SELECT`/`WITH` statement, 100-row cap).
- **`calculator`**: safe arithmetic evaluator for totals, percentages and
  rounding (`+`, `-`, `*`, `/`, parentheses, `round(value, digits)`,
  `abs`, `min`, `max`), used to verify derived numbers before stating them.

A static schema summary is injected once at startup. Each request gets a trailing
context block with the current local time and UTC time (plus a live snapshot of
the timer, today/week/month/last-month totals, recent transactions and document
names), so Sky can resolve “today”, “this week”, etc. without extra tool calls.
Stored timestamps are ISO-8601 UTC and UTC is the analytical default for
day/week/month bucketing unless the user explicitly asks for local time. Every
reply logs call stats, per-tool call counts, token usage, timings, and on failure
the same stats plus the error to stdout and the `SKY_RUN_LOG` file; API errors
still return nothing stored to chat history. Unrecognised accepted stop reasons
are logged via `finish_reason=...`. The transport retries 408/429/5xx and transient network
errors up to 3 times within a 3-minute overall call deadline, and a `length`
finish_reason asks the model to continue (at most twice) while `content_filter`
fails clearly.

## Settings

The Settings screen stores the theme preference in the backend (`PATCH
/api/settings`) and caches it in `localStorage` only to avoid a flash before
the settings response arrives. The OpenCode API key is kept in memory for the web session (never
`localStorage`) and stored in `flutter_secure_storage` in Flutter. The model is fixed to DeepSeek V4.1 Flash 1214 and model selection
is disabled for now. Leave the key empty to use the `OPENCODE_API_KEY`
environment variable or the machine's `opencode` login.

## Verify

```bash
just          # all gates below
just gen      # regenerate contract types and design tokens
just check-gen
```

`just` runs: generated files fresh (`tool/export_contract.dart --check`,
`tool/gen-tokens.mjs --check`, `scripts/gen-contract.mjs --check`), core and
server `dart analyze --fatal-infos` + tests, server tests again under
`TZ=America/New_York`, web build + lint + `check:contract`, and Flutter
`flutter analyze` + `flutter test`.
`check:contract` scans `apps/sky_web/src/` for copied backend limits, reply
literals, or the default model; it is a tripwire, not a proof. Rule scenarios
live in `packages/sky_core/test/scenarios/` and run through both the facade and
HTTP. See `STATUS.md` for current behaviour and `AGENTS.md` for invariants.
