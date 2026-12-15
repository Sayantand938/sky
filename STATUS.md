# Status

## Current behaviour

- Single chat screen at `/` with four states: loading skeletons, unreachable panel
  with Retry, empty state, and loaded conversation.
- Messages are sent to the OpenCode Go Chat Completions API using the fixed default
  model DeepSeek V4.1 Flash 1214 (`deepseek-v4.1-flash`), with recent conversation
  history as context. The API key can be set in Settings (stored in browser
  `localStorage`); without a saved key the backend falls back to `OPENCODE_API_KEY`
  or the local `opencode` login. Model switching is disabled for now. Exchanges persist in SQLite via Drift and reload in chronological
  order. Provider failures show under the composer and store nothing.
- Bot replies render rich Markdown (GFM: headings, lists, tables, code blocks,
  blockquotes, links) with no bubble/background/border; user messages render as
  right-aligned plain-text bubbles.
- Full-viewport Material 3-style layout with System / Light / Dark themes (persisted
  in `localStorage`). Settings includes Appearance, Model, OpenCode Go API key, and
  Shortcuts cards. The theme switcher is an animated pill segmented control with a
  sliding, theme-aware thumb and stable description text that does not wrap-shift
  the layout.
- Composer: Enter sends, Shift+Enter adds a line, `/new` clears the conversation on
  screen and in storage (via `DELETE /api/messages`), blank submissions render the
  backend `field: "text"` validation under the input, and limits come from
  `GET /api/contract`. The send button is a 36px rounded square with a paper-plane
  icon; the bottom hint/counter row has been removed.
- Header count is the server's `totalMessages`; the custom Sky logo mark comes from
  the provided SVG and adapts to light mode with a neutral badge.
- Local-only HTTP boundary: loopback bind, origin allow-list including
  `*.localhost`, JSON content-type check, 1 MiB body cap, request ids and logs.

## Known limitations

- No editing, auth, or multi-user rooms.
- Replies are non-streaming and the client waits for the complete response.
- One schema version (v1), so no migration path is exercised yet.
- Model selection is locked to the default model until the switcher is added later.
- Context window uses the most recent 20 messages.
