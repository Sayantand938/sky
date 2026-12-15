# Sky — AI chat

A one-screen chat app built as a React frontend with a pure Dart + Drift backend.
You send a message; Sky replies using OpenCode Go (`deepseek-v4.1-flash`,
DeepSeek V4.1 Flash 1214) with conversation history as context. Replies support Markdown. Only
your messages render in chat bubbles — bot replies are rendered Markdown on the
canvas. Type `/new` in the composer to clear the conversation.

## Run

```bash
npm install
cd server && dart pub get && cd ..
./start.sh
```

With portless installed and trusted, the frontend is served at
`https://sky.localhost` (and `portless get sky` recovers it). The backend listens on
`127.0.0.1:8080` by default. If 8080 is already taken, choose another backend port:

```bash
PORT=8090 ./start.sh
```

`start.sh` refuses busy ports, waits for `/health`, exports `SKY_PROXY_PORT` so the
Vite proxy matches `PORT`, and stops both halves on Ctrl-C. Set `PORTLESS=0` to use
raw Vite on `http://localhost:5173` (override with `VITE_PORT`).

## Environment

| Variable | Default | Meaning |
|---|---|---|
| `HOST` | `127.0.0.1` | Backend bind address (local only) |
| `PORT` | `8080` | Backend port; `start.sh` also uses it for the Vite proxy |
| `SKY_DB_FILE` | `data/sky.db` (under `server/`) | SQLite database file |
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
    "defaultModel": "deepseek-v4.1-flash"
  }
}
```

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
  both messages atomically. Provider failures return `502` and store nothing.
- `404` for unknown routes, `403` for non-local origins.

## Settings

The Settings screen stores the OpenCode API key in browser `localStorage`
(`sky.apiKey`). The model is fixed to DeepSeek V4.1 Flash 1214 and model
selection is disabled for now. Leave the key empty to use the
`OPENCODE_API_KEY` environment variable or the machine's `opencode` login.

## Verify

```bash
cd server && dart analyze && dart test
cd server && TZ=America/New_York dart test
npm run build && npm run lint && npm run check:contract
```

`check:contract` scans `src/` for copied backend limits, reply literals, or the
default model; a clean run is a tripwire, not a proof. See `STATUS.md` for current
behaviour and `AGENTS.md` for invariants.
