# Working in Sky

Current state: `STATUS.md`. Setup, facade and API: `README.md`.

## Repo layout (monorepo; keep this shape)
- `apps/sky_web/`: React + Vite frontend (HTML/CSS/TS, `src/`).
- `apps/sky_flutter/`: Flutter app importing `packages/sky_core` directly
  (embedded backend, no HTTP server), never forks backend logic.
- `packages/sky_core/`: the single backend package (domain, application,
  infrastructure, tools, Drift/SQLite, OpenCode Go engine).
- `packages/sky_server/`: thin shelf HTTP/SSE adapter over `sky_core` plus
  `bin/server.dart`, server-only config, and API tests.
- `design/tokens.json`: colours, font, schemes and shadows for web and Flutter.
- `contract/contract.json`: generated wire types and enum ids from the core.
- `tool/gen-tokens.mjs`: one generator for web tokens and Flutter `AppColors`.

Dependency direction: `apps/sky_web -> packages/sky_server -> packages/sky_core`;
`apps/sky_flutter -> packages/sky_core`. Never the reverse. Develop on web +
server first, then port only UI/state to Flutter against the same core.

## Flutter port decisions (flutter-port-parity)
- Target form: embedded core. Flutter depends on `packages/sky_core` by path,
  imports only `package:sky_core/sky_core.dart`, and calls the typed
  `SkyBackend` facade directly; no HTTP/SSE client or server in the app.
- Oracle: `apps/sky_web` stays frozen to bugfixes (plus inert `data-k` parity
  keys) while the port is measured; feature work lands in core and both apps.
- Platforms: Linux desktop and Android. Flutter web is not a target because
  the embedded core uses `dart:io` and native SQLite.
- Data: the app opens SQLite via `path_provider` and the shared core bootstrap
  (backup, migrate, seed, close).

## Backend is the source of truth
`apps/sky_web/src/` calls the API, holds ephemeral UI state and formats server
values. Every rule (validation, limits, reply text, message ordering/counts,
settings defaults, persistence) lives in `packages/sky_core/`. Keep
`packages/sky_server` routes thin 1:1 wrappers over core facade methods; no
business rules in HTTP handlers. The contract tripwire in
`apps/sky_web/scripts/check-frontend-contract.mjs` is a tripwire, not a proof.

## Layers
- `sky_core/domain/`: pure Dart types, validation, reply engine, runtime config,
  repository interfaces. Imports only `dart:math`, `dart:convert` and other
  domain files.
- `sky_core/application/`: services (`ChatService`, `ActionService`,
  `SettingsService`), the typed facade `SkyBackend`, `contract.dart`, and
  `ApiFailure`; pure Dart, no `dart:io`/Drift/shelf.
- `sky_core/infrastructure/`: the only Drift/SQLite/`dart:io` code,
  repositories, backup helper, tools, OpenCode Go HTTP client, seeding.
- `sky_server/lib/src/http/`: shelf routes, body parsing, JSON helpers, handler
  wrapper. `AppServices` requires the non-nullable `SkyBackend` facade.
- `sky_core/lib/sky_core.dart`: the public barrel; server and Flutter import only
  this, never `src/`.

## Single sources (edit these, never the generated files)
| Fact | Lives in | Reaches |
|---|---|---|
| Rules, limits, defaults, reply text | core `domain/` + `application/` | server, Flutter, web via API |
| Wire types and enum ids | `sky_core/lib/src/application/contract.dart` | `contract/contract.json` -> web `src/shared/contract.gen.ts` |
| Colours, font, schemes, shadows | `design/tokens.json` | web `tokens.gen.css` + `config/themes.gen.ts`, Flutter `theme/tokens.g.dart` |
| Rule scenarios | `sky_core/test/scenarios/` | core facade tests and server HTTP tests |

Run `just gen` after editing `contract.dart` or `tokens.json`, and
`just drift` after changing Drift tables. `just check-gen` (part of `just`)
fails on stale generated files.

## Invariants
- Bot replies come from OpenCode Go via `OpenCodeGoReplyEngine` in
  `infrastructure/open_code_go_reply_engine.dart`, except writes/destructive-only
  turns where the model wrote no text alongside the calls: those replies are
  backend receipts from `ReceiptFormatter` without another model call. If the
  model included text with write calls, the loop continues with the tool results.
  Destructive ops never run from a model call; they are parked as pending actions
  and run only via `POST /api/actions/{id}/confirm`. The model comes from the
  backend settings (`ChatModel` in `domain/settings.dart`; default
  `AppSettings.defaultModel` = `deepseek-v4.1-flash`, displayed as
  `DeepSeek V4.1 Flash 1214` with high reasoning effort; alternative
  `muse-ember-1.1` displayed as `Muse Ember 1.1` with xhigh effort), exposed
  by `GET /api/contract` and `GET/PATCH /api/settings`. Do not hard-code
  reply text or the default model in frontend code.
- Chat history (most recent messages) is sent to the model as a stable payload:
  static system prompt and tool schemas first, history next, then a per-request
  trailing system context (clock + live snapshot). Streamed replies use
  `POST /api/messages/stream` (SSE) with the same validation, idempotency and
  storage as `POST /api/messages`; DSML never reaches the stream.
  The client may send its own OpenCode key per request; the backend falls back to
  `OPENCODE_API_KEY` or the machine's `opencode auth export` login. The user
  picks the model in Settings; the backend persists the choice and sends its
  wire id and reasoning effort with each request.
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
  literal in frontend code. Web types and enum ids come from generated
  `contract.gen.ts`; limits/defaults stay runtime data from the API.
- The theme preference is a backend setting (`GET/PATCH /api/settings`,
  persisted in SQLite schema v5). `localStorage` in web and
  `shared_preferences` in Flutter hold only a pre-paint cache, never the source of
  truth. The web API key is memory-only for the session (never `localStorage`); the
  Flutter API key lives in `flutter_secure_storage`, never `shared_preferences`. PATCH is partial: an absent `theme` keeps the stored
  value; an unknown value is `400` with `field: "theme"`.
- Counts come from SQL aggregates (`COUNT(*)`) and are sent as `totalMessages`;
  the header never reads `messages.length` for the count. Lists return envelopes
  built by the core type's `toJson()`.
- The HTTP boundary stays local-only: bind `127.0.0.1`, reject non-local origins
  (allow `localhost`, `127.0.0.1`, `::1`, `*.localhost`), require JSON writes,
  cap bodies at 1 MiB, and route responses through the shared helpers.
- Timestamps are ISO-8601 UTC; reply time is stored after the user message so
  ordering is deterministic.
- Migrations bump `currentSchemaVersion`, run in one transaction, are idempotent,
  preserve data, back up older files to `<db>.v<old>.bak`, and have a test from
  every older schema version to current.
- `packages/sky_server/data/` is runtime data and ignored; generated
  `sky_core/lib/src/infrastructure/database.g.dart` is tracked.

## Behaviour tests run twice
`packages/sky_core/test/scenarios/` holds rule scenarios written against a
`SkyDriver`. `sky_scenarios_test.dart` runs them through `SkyBackend` (the
facade Flutter calls) and `packages/sky_server/test/api_scenarios_test.dart`
runs the same file over HTTP, mapping `{error, field}` back to `ApiFailure`.
Add a rule scenario there, not only a per-layer test; HTTP-only behaviour
(shape errors, content type, origin) stays in the server tests.

## Verify
`just` runs every gate: generated files fresh, core and server
`dart analyze --fatal-infos` + tests, server tests again under
`TZ=America/New_York`, web build + lint + contract check, and Flutter
`flutter analyze` + `flutter test`.
`just dev` starts the backend and web frontend.
