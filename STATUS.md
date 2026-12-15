# Status

## Current behaviour

- Single chat screen at `/` with four states: loading skeletons, unreachable panel
  with Retry, empty "Say ping." state, and loaded conversation.
- Sending `ping` (trimmed, case-insensitive) returns `pong`; other text gets the
  hint `Try sending ping.`. All exchanges persist in SQLite via Drift and reload in
  chronological order. The user message renders immediately, then a typing indicator
  runs for 1–2 seconds before the reply appears.
- Full-viewport Material 3-style dark layout: tonal dark neutral surfaces, rounded
  shapes, elevation shadows, a clean top app bar, and a detached `28px`-rounded
  floating composer (composer max width `7xl`, messages `6xl`). The palette is
  fully monochromatic grayscale; user messages render as light rounded bubbles,
  while bot replies have no bubble, background, or border: a circular sparkle avatar,
  "Sky" label, plain text, and timestamp directly on the surface. The whole
  interface uses the bundled JetBrains Mono variable font.
- Composer: Enter sends, Shift+Enter adds a line, `/new` clears the conversation
  on screen and in storage (via `DELETE /api/messages`), blank submissions go to
  the backend and render its `field: "text"` validation under the input, and the
  character counter/textarea limit come from `GET /api/contract`.
- Client generates message ids; a failed send reuses the same id if the same draft
  is retried, so server writes are idempotent.
- Header count is the server's `totalMessages`.
- Full-screen Settings page opened from the header gear (back button or Escape returns
  to chat) switches appearance between System, Light, and Dark in a section-card layout
  ready for more settings screens; the choice persists in `localStorage` and is applied
  before paint.
- Local-only HTTP boundary: loopback bind, origin allow-list including
  `*.localhost`, JSON content-type check, 1 MiB body cap, request ids and logs.

## Known limitations

- No editing, auth, or multi-user rooms.
- Replies are immediate and non-streaming.
- One schema version (v1), so no migration path is exercised yet.
- The `Try sending ping.` fallback is a product default chosen for this demo, not
  a user-specified rule.
- Themes are limited to System, Light, and Dark (Material tonal grayscale surfaces,
  inverted primary, elevation and rounded shapes); no custom accent colors.
