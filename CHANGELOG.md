# Changelog

All notable changes to Sky are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Planned
- A proper app icon (current launcher icon is the Flutter default).
- Proactive check-ins — Sky messages the user first (reminders,
  overdue tasks, goal warnings).
- Voice support: Kokoro TTS (spoken replies) + Parakeet ASR (spoken
  messages), on-device.
- File uploading in chat for Sky to read and absorb.

## [1.1.0] - 2026-12-23

### Added
- **Single source of truth for conversation state**: the GUI now
  drives the same `ChatDriver` as the CLI. `ChatPage` renders
  `driver.session.messages` with no local message mirror (its only
  local state is ephemeral UI: typing indicator, stagger-reveal
  queue); `SettingsPage` reads/saves AI configuration through the
  engine directly; `SkyApp` lost its session and settings mirrors
  and all persistence callbacks (`onMessagesChanged`,
  `onCompactionChanged`, `onNewSession`, `onSettingsSaved`).
  `ChatDriver` gained: synchronous user-message append (optimistic
  UI), a serialized reply flow (concurrent sends queue safely), an
  epoch guard (in-flight replies go stale on `/cls`//new`),
  `addSkyMessage` (BYOK hint) and `fetchBriefing` (persisted
  proactive briefing). Report-marker parsing and marker-aware
  bubble splitting moved into the domain (`parseReportMarker`,
  `splitReplyBubbles`) shared by every frontend.
- **Headless CLI** (`bin/sky.dart` + `lib/cli/sky_cli.dart`): one-shot
  (`dart run bin/sky.dart "message"`) and REPL modes over the same
  engine contract — `/new`, `/cls`, `/export`, `/import` (with typed
  confirmation), `/help`, `/exit`; exit codes 0/1/64 (BYOK guard).
  Shares the data directory and `sky_settings.json` with the GUI.
- **Import/export of memory data**: versioned, validated JSON archive
  of everything under `memory/` (markdown + JSON trackers, notebook
  included; settings and sessions never). Import replaces contained
  files, rejects unsafe paths before writing anything. Engine
  contract gains `exportData()` / `importData()`.
- **`ChatDriver`** (`application/chat_driver.dart`): the canonical
  send-flow orchestration (append + persist, compaction, reply,
  split, persist) as pure Dart over the engine contract — see the
  single-source-of-truth entry above for its current role.
- **Shared data-dir resolution** (`infrastructure/data_dir.dart`):
  the pure-Dart core now owns where Sky's data lives; the Flutter
  `storage_paths.dart` delegates to it (injecting path_provider).
- **Engine/frontend decoupling**: new `SkyEngine` contract
  (`application/engine.dart`, extends the chat contract) covering
  settings, sessions, reports and seeding; new `MistralSkyEngine`
  (infrastructure) owns all stores, the backend, persistence and
  first-run seeding. `lib/main.dart` is now the thin composition
  root (the only app file importing infrastructure); `lib/app.dart`
  and features import only the pure `sky_core.dart` barrel. Sky's
  persona and memory templates moved into the engine package, so
  any frontend gets identical behavior.
- Full CRUD on all JSON trackers: new `update_time_entry`,
  `update_finance_entry`, `update_journal_entry`, `update_goal`
  tools (edit in place, omitted fields unchanged, empty note
  clears) and `delete_journal_entry` (confirmation-gated) — every
  store now supports create/read/update/delete, matching the
  markdown memory files' existing CRUD.

### Changed
- **Maintainability refactor — no behavior change** (all 288 core +
  52 app tests green before and after): every source file is now
  under ~400 lines so edits stay surgical. Domain types moved out of
  the store files into `domain/` (stores re-export them); the
  2884-line `MistralSkyBackend` decomposed into the chat loop +
  `chat_transport.dart` (HTTP/errors/parsing) +
  `system_prompt.dart` (prompt assembly) + `prompt_texts.dart`
  (fixed prose) + `confirmation_gate.dart` + per-domain
  `tools/<domain>_tool_schemas.dart` / `tools/<domain>_tools.dart`;
  the legacy journal import moved to `journal_migration.dart`;
  `chat_page.dart` lost its build methods to
  `features/chat/widgets/` (`MessageList`, `ChatComposer`,
  `ChatAppBar`) and `stagger_reveal.dart`; the 2951-line backend
  test suite split into `test/backend/` per domain with shared fakes
  in `test/helpers/`; the oversized store/driver test files split
  along their group seams.

### Fixed
- Session id collision: two sessions created within the same
  millisecond shared an id and the second overwrote the first's
  file; `SessionStore.create()` now retries until the id is unique
  on disk.

## [1.0.0] - 2026-12-23

First release. Sky is a Material 3 chat app where you talk with an AI
persona ("Sky") — part life assistant, part confidant — running on your
own Mistral API key (BYOK), with agentic tools over local data.

### Added

**Chat & persona**
- Material 3 chat screen with JetBrains Mono font, three themes, and a
  settings page (API key, provider, model — Mistral only: Flash 5 / Nano 5)
- Casual, confidant-style texting: short human-like replies, often split
  into multiple messages; continuous chatting (composer keeps focus after
  send); `/` key focuses the composer on desktop
- Slash commands: `/new` (new session), `/cls` / `/clear` (clear the
  current session's messages)
- Sessions persist to disk; context compaction for long conversations
- BYOK: no embedded API key — empty-key guard shows an in-chat hint
  pointing to Settings

**Agentic tools (31 total)**
- Memory: markdown files about people + `me.md`, with an index file;
  Sky reads/edits/deletes them and fills `me.md` organically from chat
- Her private notebook: her own scratchpad, hidden from the user UI
- Time tracking (start/stop/category/tags), finance tracking, journal
  entries, tasks/todos, goals & budgets — all queryable
- `jq` queries over the JSON stores (sandboxed, read-only, file enum)
- SQL queries over a local SQLite database
- HTML report generation: one-page reports sent as files in chat, with
  style guidance (JetBrains Mono, minimalist, proper charts)
- Git-diff-style patch edits for surgical file changes
- Parallel/batched tool calls in a single request
- Confirmation flow for destructive actions, asked in-message

**Android**
- Android platform (`com.sayantan.sky`, minSdk 24)
- Release signing wired to `~/android-signing-keys/<app>/` (outside the
  repo; 100-year certificate, PKCS12); unsigned fallback when keys absent
- INTERNET permission in the main manifest (release builds were
  network-blocked without it)
- `jq` on Android via bundled `libjqffi.so` + dart:ffi (`FfiJqRunner`)
- In-app WebView report viewer (no external browser needed)

**Linux**
- Release AppImage (`dist/sky-0.1.0-x86_64.AppImage`)
- Base-dir data resolution: portable mode (cwd) → `$XDG_DATA_HOME/sky`
  → fallback; Android uses the app documents dir

**Engineering**
- Pure-Dart core package (`packages/sky_core`) with contract-first
  backend access; UI kit in `lib/ui/` (SDK extraction candidate)
- Marionette MCP wiring for responsiveness testing (debug-only)
- 37 widget tests + 220 core unit tests; `flutter analyze` clean
