# Sky

![CI](https://github.com/Sayantand938/sky/actions/workflows/ci.yml/badge.svg)

A Material 3 chat app where you talk with **Sky** — an AI confidant and
life assistant who runs on **your own Mistral API key** and keeps her
memory in plain local files. Part executive coordinator, part grounded
sounding board: she helps you organize your time, tracks your money and
tasks, journals with you, and remembers what matters across sessions.

| Desktop (Linux) | Mobile (Android) |
|---|---|
| ![](docs/screenshot-desktop.png) | ![](docs/screenshot-mobile.png) |

## Highlights

- **Talks like a person, not a chatbot** — short casual bubbles, longer
  replies arrive as multiple texts a beat apart, composer keeps focus
  for continuous chatting, `/` focuses the input on desktop.
- **BYOK (bring your own key)** — zero embedded credentials. Paste your
  Mistral key on the settings page (gear icon); it never leaves your
  device. Models: Mistral Flash 5 / Nano 5.
- **Permanent memory in markdown** — `me.md` (you), one file per person
  she meets, an auto-maintained `index.md`, and her own operating manual
  (`agents.md`) which she edits herself. She fills `me.md` organically
  from conversation, like a friend who remembers.
- **Her private notebook** — a scratchpad that is hers alone; hidden
  from the UI and from you by design.
- **Actually agentic** — 36 tools: she breaks goals into steps, uses
  tools autonomously, verifies her own results, and asks for
  confirmation in-chat before destructive actions.
- **Life tracking** — time entries (running timers, categories, tags),
  finances (expenses/income, exact store-computed totals), journal
  entries (searchable — "when did I last…"), tasks/todos with overdue
  markers, and goals & budgets with ON TRACK / WARNING / EXCEEDED
  status. All arithmetic is computed by the store, never by the model.
- **Query superpowers** — sandboxed read-only `jq` over her JSON stores
  (on Android via a bundled `libjqffi.so` + dart:ffi), SQL over a local
  SQLite database, and a safe expression `calculate` tool.
- **HTML reports** — ask for a report and she sends a self-contained
  one-page HTML file (minimalist style, JetBrains Mono, hand-written
  SVG charts) as a tappable card in chat; opens in your browser on
  Linux, in an in-app viewer on Android.
- **Sessions & compaction** — conversations persist to disk; `/new`
  starts fresh, `/cls` clears the screen; long histories compact
  automatically (120k-token trigger, 15k verbatim tail + summary).

## Quick start

```sh
git clone https://github.com/Sayantand938/sky.git
cd sky
flutter pub get
flutter run            # Linux desktop
# or: flutter build apk --release --target-platform android-arm64
# or: flutter build linux --release
```

On first launch Sky introduces herself and asks for your Mistral API
key — paste it on the settings page (gear icon) and start chatting.
Get a key at [console.mistral.ai](https://console.mistral.ai).

**Android releases** are signed with a keystore that lives outside
this repo on the owner's machine (see `docs/INTERNALS.md`); CI builds
are unsigned by design. **Linux** releases ship as an AppImage.

## Slash commands

Type these in the message box:

| Command | What it does |
|---|---|
| `/new` | Start a fresh session (the old one stays saved on disk) |
| `/cls` / `/clear` | Clear the current session's messages from screen and context |

## Your data

Everything is local-first, in plain human-readable files:

- **Linux:** `~/.local/share/sky/` (or `$XDG_DATA_HOME/sky`)
- **Android:** the app's documents directory + `/sky`
- **Portable mode:** run the app from any folder containing
  `sky_settings.json` / `memory/` / `sessions/` and it uses that folder

`memory/` holds her markdown memory + JSON trackers, `sessions/` holds
chat history, `reports/` holds generated HTML reports. All of it is
gitignored — personal data never enters the repo. The one thing that
leaves the device is what she reads into a chat turn, processed by the
Mistral API (this includes her notebook when she reads it).

## Development

```sh
flutter analyze                 # must be clean
flutter test                    # widget + CLI tests (52)
cd packages/sky_core && dart test   # core unit tests (288)
```

**Architecture:** the backend is a pure engine behind a strict
contract. `lib/main.dart` is the composition root (the only app file
importing infrastructure); it builds `MistralSkyEngine` — which owns
every store, the Mistral backend, persistence and seeding — and hands
it to the UI through the `SkyEngine` contract
(`packages/sky_core/lib/src/application/engine.dart`). The UI imports
only the pure `sky_core.dart` barrel, so the engine is reusable by any
frontend and the UI is changeable without touching backend logic. Two
frontends exist today — the Flutter app and the headless CLI
(`bin/sky.dart`) — and both drive the same `ChatDriver` (pure Dart),
the single source of truth for conversation state: messages,
compaction and persistence live there, not in any UI. The GUI keeps
no session or settings mirror; a new frontend needs no callback
choreography to reimplement.

- **[AGENTS.md](AGENTS.md)** — the binding engineering rules (pure-Dart
  core, contract-first backend, UI kit first, immutable domain types).
- **[docs/INTERNALS.md](docs/INTERNALS.md)** — deep technical docs:
  architecture, memory system, tool design, compaction budgets,
  signing, data-dir resolution.
- **[CHANGELOG.md](CHANGELOG.md)** — release history (Keep a Changelog).
- **[lib/ui/README.md](lib/ui/README.md)** — the component-kit method.

Built with **flutter_scaffolder** — app shell + pure-Dart core +
`lib/ui` component kit.

## Headless CLI

Sky runs without the GUI — same engine, same memory, same tools:

```sh
dart run bin/sky.dart "what's on my plate today?"   # one-shot
dart run bin/sky.dart                              # REPL on stdin
```

It uses the same data directory as the GUI (portable cwd, else the
platform default) and the same `sky_settings.json` — so the API key
you configured in the app just works. REPL commands: `/new`, `/cls`,
`/export [path]`, `/import <path>` (asks to confirm), `/help`,
`/exit`. Exit codes: `0` ok · `1` chat failure · `64` no API key
(BYOK).

**Import/export:** `/export` writes a versioned JSON archive of
everything under `memory/` (markdown + JSON trackers, including her
notebook) — settings and sessions are never included. `/import`
validates the archive (app, version, safe paths under `memory/`) and
replaces the contained files; anything not in the archive is left
untouched. Use it to back up, move between devices, or hand Sky a
file to absorb.

## Roadmap

- **A proper app icon** — the current launcher icon is the Flutter
  default; design a real identity for Sky.
- **Proactive check-ins** — Sky messages you first (reminders, overdue
  tasks, goal warnings) instead of only replying.
- **Voice: Kokoro TTS + Parakeet ASR** — she speaks her replies aloud
  (Kokoro text-to-speech) and understands spoken messages (Parakeet
  speech-to-text), fully on-device.
- **File uploading** — attach files in chat for Sky to read and absorb
  (documents, exports, data files).

## License

No license chosen yet — all rights reserved by the author. Open an
issue if you want to discuss usage.
