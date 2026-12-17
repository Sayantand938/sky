# Status


> Repo layout: `apps/sky_web` (React UI), `packages/sky_core` (single embedded backend package), `packages/sky_server` (thin shelf HTTP adapter), `apps/sky_flutter` (Flutter client embedding `sky_core`).
## Current behaviour

- Single chat screen at `/` with four states: loading skeletons, unreachable panel
  with Retry, empty state, and loaded conversation.
- Messages are sent to the OpenCode Go Chat Completions API using the model
  chosen in Settings (default DeepSeek V4.1 Flash 1214, `deepseek-v4.1-flash`,
  reasoning effort high; alternative Muse Ember 1.1, `muse-ember-1.1`, effort
  xhigh), with recent conversation
  history as context. The API key can be set in Settings (stored in browser
  `localStorage`); without a saved key the backend falls back to `OPENCODE_API_KEY`
  or the local `opencode` login. The model choice is a backend setting persisted
  in SQLite and applied to new messages. Exchanges persist in SQLite via Drift and reload in chronological
  order. Provider failures show under the composer and store nothing.
- Bot replies render rich Markdown (GFM: headings, lists, tables, code blocks,
  blockquotes, links) with no bubble/background/border; user messages render as
  right-aligned plain-text bubbles.
- Full-viewport Material 3-style layout with System / Light / Dark themes. The
  theme preference is stored by the backend (`GET/PATCH /api/settings`, SQLite
  schema v5); web `localStorage` and Flutter `shared_preferences` hold only a
  pre-paint cache. The Settings screen has loading, unreachable/Retry, and loaded
  appearance states. Settings includes Appearance, Model, OpenCode Go API key, and
  Shortcuts cards. The theme switcher is an animated pill segmented control with a
  sliding, theme-aware thumb and stable description text that does not wrap-shift
  the layout.
- Composer: Enter sends, Shift+Enter adds a line, `/new` asks for confirmation, then clears the conversation on
  screen and in storage (via `DELETE /api/messages`), blank submissions render the
  backend `field: "text"` validation under the input, and limits come from
  `GET /api/contract`. The send button is a 36px rounded square with a paper-plane
  icon; the bottom hint/counter row has been removed.
- Settings: `GET /api/settings` returns `{theme, model}`; `PATCH /api/settings`
  accepts a partial `{theme, model}` and validates it in the core (unknown
  values are 400 with `field: "theme"` or `field: "model"`). The API key is kept in memory for the web session (never in `localStorage`) and
  stored in `flutter_secure_storage` in Flutter.
- Header count is the server's `totalMessages`; the custom Sky logo mark comes from
  the provided SVG and adapts to light mode with a neutral badge.
- Local-only HTTP boundary: loopback bind, origin allow-list including
  `*.localhost`, JSON content-type check, 1 MiB body cap, request ids and logs.

- Generated sources: `design/tokens.json` feeds web tokens and Flutter
  `AppColors`; `contract.dart` feeds `contract/contract.json` and web
  `contract.gen.ts`. Rule scenarios run through both the facade and HTTP.

## Known limitations

- No editing, auth, or multi-user rooms.
- Streaming is enabled by default; the client falls back to the non-streaming
  `POST /api/messages` endpoint if the stream request fails before any event.
- Schema version is v5; startup backs up older files and migrates v1-v4 stores
  (messages, sessions, transactions, pending_actions, settings).
- Only two chat models are offered (DeepSeek V4.1 Flash 1214 by default and
  Muse Ember 1.1); the choice is stored as a backend setting.
- Context window uses the most recent 20 messages.
- Agent loop: bounded tool rounds (6) and total tool calls (12); reads run
  concurrently, writes are barriers, destructive calls are parked for button
  confirmation (duplicate identical destructive calls reuse the parked action),
  writes-only turns with no model text return deterministic receipts without
  another model call while turns with text continue, and a forced final no-tools
  call (tool schemas omitted plus a nudge to answer from gathered data, with
  stray DSML stripped) is the safety net. Transient model-call failures retry up
  to 3 times (honoring Retry-After) within a 3-minute overall call deadline before
  streaming text; finish_reason length continues twice, function_call/end_turn
  are accepted appropriately, and content_filter/empty unknown stops fail clearly.
  Tool results are capped at 16000 chars each and 80000 chars accumulated per
  reply as a hard stop, with query_data rows dropped whole when truncated;
  document reads cap at 7000 chars per call. Per-reply logs include calls, tokens,
  cached tokens, timings, ttft, and per-tool call counts, and are appended to
  `SKY_RUN_LOG` (`data/runs.log` by default); failed replies log the same stats
  plus the error instead of staying silent, and unrecognised accepted stop
  reasons log `finish_reason=...`. Stored timestamps are UTC and prompts make UTC
  the analytical default unless the user asks for local time.
- Stable prompt prefix (static system prompt + tool schemas), trailing per-request
  context with clock and live snapshot (timer, today/week/month/last-month totals,
  recent transactions, document names), plus a startup database schema summary
  and example SQL queries.
- Documents are off for now: Sky says reading PDFs/documents and editing them
  are coming later. The `documents` tool code and its tests remain but are not
  registered in `sky_bootstrap.dart`.
- Timer sessions live in the `sessions` table (schema v2) with typed tools
  `start_session`, `stop_session`, `update_session`, `list_sessions`,
  `delete_session`; one active session at a time.
- Finance tracking (schema v3) is account-free and INR-only with integer paise in
  `transactions` (`type`, `amount_minor`, `category`, `person`, `place`,
  `method`, `description`, `tags`, `occurred_at`, soft `deleted_at`) and typed
  tools for income/expense/list/update/delete/restore/balance.
- Safe arithmetic verification via `calculator` (totals, percentages,
  rounding; no code execution).
- Read-only analytics via `query_data` and `describe_schema` (read-only SQLite
  connection, single SELECT/WITH, row/cell caps). Consolidated tools are injected
  in order: `finance`, `timer`, `query_data`, `describe_schema`,
  `calculator`;
  `finance` also has a `summarize` aggregate op.
- Pending destructive actions expire after 15 minutes; `POST /api/actions/{id}/confirm`
  and `/cancel` execute or cancel them without a model call and append a bot
  message. Bot messages carry their actions in API responses, and the UI shows
  Confirm/Cancel buttons plus status labels.
