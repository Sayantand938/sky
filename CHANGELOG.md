# Changelog

All notable changes to Sky are documented here. The format is based on
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project
adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Planned
- Import/export support for memory markdown files and JSON data files
  (time, finance, journal, tasks, goals) — backup, move between devices,
  or hand Sky a file to absorb.
- A proper app icon (current launcher icon is the Flutter default).
- Headless / CLI mode — use Sky from the command line only, no GUI.
- Proactive check-ins — Sky messages the user first (reminders,
  overdue tasks, goal warnings).
- Voice support: Kokoro TTS (spoken replies) + Parakeet ASR (spoken
  messages), on-device.
- File uploading in chat for Sky to read and absorb.
- `update_time_entry` tool — edit a mistaken time entry in place
  (today: delete + re-add only).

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
