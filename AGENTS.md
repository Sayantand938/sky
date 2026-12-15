# Working in Sky

Current state: `STATUS.md`. Setup and API: `README.md`.

## Backend is the source of truth
`src/` calls the API, holds ephemeral UI state and formats server values. Every
rule (validation, limits, reply text, message ordering/counts, persistence) lives
in `server/`.

## Layers
- `domain/`: pure Dart types, validation, reply engine, repository interface.
- `application/`: `ChatService` over the interface; throws `ApiFailure`; no IO.
- `infrastructure/`: the only Drift/SQLite code, repositories, backup helper.
- `http/`: shelf routes, body parsing, JSON helpers, handler wrapper.

## Invariants
- The bot reply rule is `PingPongReplyEngine` in `domain/reply_engine.dart`:
  trimmed lower-case `ping` → `pong`, otherwise `Try sending ping.`. Do not hard-code
  reply text in `src/`.
- `POST /api/messages` is idempotent by client-supplied `id`. The server stores the
  user message and reply with ids `<id>` and `<id>-reply` in one transaction;
  retries return the saved exchange and must not insert duplicates.
- Only user messages get a chat bubble. Bot replies are plain text with a mark and
  label; do not wrap bot content in a bubble/background/border.
- Message limits live in `MessageLimits` and are exposed through
  `GET /api/contract`. Keep the composer limit driven by that response, not a
  literal in `src/`.
- Counts come from SQL aggregates (`COUNT(*)`) and are sent as `totalMessages`;
  the header never reads `messages.length` for the count.
- The HTTP boundary stays local-only: bind `127.0.0.1`, reject non-local origins
  (allow `localhost`, `127.0.0.1`, `::1`, `*.localhost`), require JSON writes,
  cap bodies at 1 MiB, and route responses through the shared helpers.
- Timestamps are ISO-8601 UTC; reply time is stored after the user message so
  ordering is deterministic.
- `server/data/` is runtime data and ignored; generated `database.g.dart` is tracked.

## Verify
```bash
cd server && dart analyze && dart test
cd server && TZ=America/New_York dart test
npm run build && npm run lint && npm run check:contract
```
