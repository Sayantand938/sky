# Working in Sky

Current state: `STATUS.md`. Setup and API: `README.md`.

## Repo layout (monorepo; keep this shape)
- `apps/sky_web/`: React + Vite frontend (HTML/CSS/TS, `src/`).
- `apps/sky_flutter/`: future Flutter app; imports `packages/sky_core` directly
  (embedded backend, no HTTP server), never forks backend logic.
- `packages/sky_core/`: the single backend package (domain, application,
  infrastructure, tools, Drift/SQLite, OpenCode Go engine).
- `packages/sky_server/`: thin shelf HTTP/SSE adapter over `sky_core` plus
  `bin/server.dart`, server-only config, and API tests.

Dependency direction: `apps/sky_web -> packages/sky_server -> packages/sky_core`;
`apps/sky_flutter -> packages/sky_core`. Never the reverse. Develop on web +
server first, then port only UI/state to Flutter against the same core.

## Backend is the source of truth
`apps/sky_web/src/` calls the API, holds ephemeral UI state and formats server
values. Every rule (validation, limits, reply text, message ordering/counts,
persistence) lives in `packages/sky_core/`. Keep `packages/sky_server` routes
thin 1:1 wrappers over core services; no business rules in HTTP handlers.

## Layers
- `sky_core/domain/`: pure Dart types, validation, reply engine, repository interface.
- `sky_core/application/`: `ChatService` over the interface; throws `ApiFailure`; no IO.
- `sky_core/infrastructure/`: the only Drift/SQLite code, repositories, backup helper,
  tools, and the OpenCode Go HTTP client.
- `sky_server/lib/src/http/`: shelf routes, body parsing, JSON helpers, handler wrapper.

## Invariants
- Bot replies come from OpenCode Go via `OpenCodeGoReplyEngine` in
  `infrastructure/open_code_go_reply_engine.dart`, except writes/destructive-only
  turns where the model wrote no text alongside the calls: those replies are
  backend receipts from `ReceiptFormatter` without another model call. If the
  model included text with write calls, the loop continues with the tool results.
  Destructive ops never run from a model call; they are parked
  as pending actions and run only via `POST /api/actions/{id}/confirm`. The model
  is fixed to `ReplyEngine.defaultModel` (`deepseek-v4.1-flash`, displayed as
  `DeepSeek V4.1 Flash 1214`), exposed by `GET /api/contract`. Do not hard-code
  reply text or the default model in frontend code.
- Chat history (most recent messages) is sent to the model as a stable payload:
  static system prompt and tool schemas first, history next, then a per-request
  trailing system context (clock + live snapshot). Streamed replies use
  `POST /api/messages/stream` (SSE) with the same validation, idempotency and
  storage as `POST /api/messages`; DSML never reaches the stream.
  The client may send its own OpenCode key per request; the backend falls back to
  `OPENCODE_API_KEY` or the machine's `opencode auth export` login. Model selection
  is disabled for now.
- The tool loop is bounded (6 tool rounds, 12 calls); the forced-final call must
  omit tool schemas, nudge the model to answer from gathered data, and strip stray
  DSML instead of failing. Cap tool-result context per result and accumulated as a
  hard stop (no early-round reservation). Failed replies must log the same stats
  line with the error. Mid-conversation loop nudges use user messages, not system
  messages.
- Stored timestamps are UTC; prompts use UTC as the analytical default for
  day/week/month bucketing unless the user explicitly asks for local time.
- Bot replies may contain Markdown and are rendered as rich Markdown; user messages
  stay plain text.
- `POST /api/messages` is idempotent by client-supplied `id`. The server stores the
  user message and reply with ids `<id>` and `<id>-reply` in one transaction;
  retries return the saved exchange and must not insert duplicates.
- Only user messages get a chat bubble. Bot replies render as Markdown with a mark
  and label; do not wrap bot content in a bubble/background/border.
- Message limits live in `MessageLimits` and are exposed through
  `GET /api/contract`. Keep the composer limit driven by that response, not a
  literal in frontend code.
- Counts come from SQL aggregates (`COUNT(*)`) and are sent as `totalMessages`;
  the header never reads `messages.length` for the count.
- The HTTP boundary stays local-only: bind `127.0.0.1`, reject non-local origins
  (allow `localhost`, `127.0.0.1`, `::1`, `*.localhost`), require JSON writes,
  cap bodies at 1 MiB, and route responses through the shared helpers.
- Timestamps are ISO-8601 UTC; reply time is stored after the user message so
  ordering is deterministic.
- `packages/sky_server/data/` is runtime data and ignored; generated
  `sky_core/lib/src/infrastructure/database.g.dart` is tracked.

## Verify
```bash
cd packages/sky_core && dart analyze && dart test
cd packages/sky_core && TZ=America/New_York dart test
cd packages/sky_server && dart analyze && dart test
cd apps/sky_web && npm run build && npm run lint && npm run check:contract
```
