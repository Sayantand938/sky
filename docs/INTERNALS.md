# Sky — internals

Deep technical documentation for contributors. For the user-facing
overview see [../README.md](../README.md). The binding engineering rules
live in [../AGENTS.md](../AGENTS.md).

## First steps

```sh
flutter create --project-name sky --org com.sayantan --platforms=android,ios,web .
# flutter create may add a default test/widget_test.dart — delete it;
# test/app_test.dart replaces it.
flutter pub get
flutter analyze && flutter test
cd packages/sky_core && dart pub get && dart test
```

## Configuration

Sky's replies come from the Mistral API through the `sky_core`
contract — `MistralSkyBackend` in
`packages/sky_core/lib/src/infrastructure/`, owned and wired by
`MistralSkyEngine` (built in the composition root, `lib/main.dart`).
The provider is fixed to Mistral; the model is one of two supported
options picked on the settings page: **Mistral Flash 5**
(`mistral-5-flash`) or **Mistral Nano 5** (`mistral-5-nano`, the
default).

The API key and model are edited on the app's **settings page** and
persisted to `sky_settings.json` (under the data directory, next to
`memory/`) — **gitignored, never commit it**. **BYOK: the app ships
with no embedded key** — on first run Sky's first message asks you to
paste your own Mistral key on the settings page (gear icon); it is
stored only on your device. The file deliberately lives outside
`memory/` so the key never reaches the model's context. If the key
leaks, rotate it in the Mistral console and update it on the settings
page.

### Backend internals (keep files small — surgical edits)

`MistralSkyBackend` is deliberately decomposed so each concern lives
in one small file (AGENTS.md maintainability rule):

- **`mistral_sky_backend.dart`** — the chat loop only: `replyTo`
  (tool-call rounds), `briefing`, `summarizeHistory`, the tool
  dispatch chain, and the per-turn tools list.
- **`chat_transport.dart`** — `ChatTransport`: one HTTP round trip,
  transport/HTTP error mapping to `ChatFailure` subtypes, and the
  response parsing helpers (`parseMessage`, `extractText`,
  `parseArgs`).
- **`system_prompt.dart`** — `buildSystemPrompt()`: assembles the
  persona + per-store context (memory files with the per-turn token
  cap, open tasks, today's journal).
- **`prompt_texts.dart`** — the fixed prompt prose (section intros,
  `briefingPrompt`, `compactionPrompt`). Exported from the infra
  barrel; edit wording here, not in the logic files.
- **`confirmation_gate.dart`** — `ConfirmationGate`: the
  destructive-tool confirmation state machine.
- **`tools/<domain>_tool_schemas.dart`** — each domain's JSON-schema
  consts; **`tools/<domain>_tools.dart`** — the executor (exports its
  schemas file, so importers see both). `tools/tool_args.dart` holds
  the shared argument parsers.
- **`journal_migration.dart`** — the legacy day-wise markdown import
  (called by `JournalStore` on first load via a write callback).

## Sessions

Conversations persist in `sessions/` (gitignored, like `memory/`) —
one JSON file per session. The latest session is restored on launch,
so a restart picks up where you left off. Commands, typed in the
message box:

- `/new` — start a fresh session; the current one stays saved on
  disk (old files are kept).
- `/cls` / `/clear` — wipe the current session's messages (screen
  and context) but keep the same session.

## Context & compaction

Both supported models have a 1M-token context window (verified
live), so long conversations never hit a wall — but every request
re-sends the whole history, so budgets keep requests fast and
cheap. All limits live in `packages/sky_core/lib/src/domain/
context_compactor.dart` (tokens estimated as chars ÷ 4):

- **History compaction** — when the not-yet-compacted history
  passes **120k tokens**, the oldest messages are folded into a
  running summary (one extra model call, rare) and only a **15k
  token** verbatim tail is sent, preceded by the summary. The full
  history stays on screen and on disk; compaction only affects what
  is sent. The summary persists in the session file
  (`compactionSummary` + `compactedUpToIndex`), survives restarts,
  and is wiped by `/cls` with everything else. Hard ceiling: 800k
  tokens (compaction always fires long before).
- **Memory-file cap** — memory files are injected into the system
  prompt every turn, capped at **30k tokens** per turn: `index.md`
  always loads in full, other files load smallest-first, and
  oversized ones truncate with a `read_memory_file` pointer she
  follows on demand.

## How she texts

Sky replies like a human texting: short bubbles, one or two sentences
each — never a wall of text. Longer replies are split into multiple
messages (a line containing only `|||` in the raw reply, see
`splitReply` in the domain) and arrive as separate bubbles a beat
apart, like someone actually typing the next text.

## Memory

Sky keeps permanent memory as markdown files in `memory/` (gitignored —
personal data, kept local): `me.md` is you, `index.md` is an
auto-maintained index of what each file holds, and Sky creates one
file per person she learns about. She manages memory through tools —
`read_memory_file`, `save_person_memory` (create/full-rewrite, with a
one-line summary for the index), `patch_memory_file` (surgical
SEARCH/REPLACE edits for small targeted changes) and
`delete_memory_file`. Every
conversation loads these files into her context, so she remembers
across sessions. She fills `me.md` organically: when you share
lasting things about yourself, she notes them naturally like a
friend who remembers — no interrogation. She also keeps **her own
operating manual** in `memory/agents.md` — how you like things
done, conventions that work between you, lessons she picks up. It
is seeded on first run, loaded into her context every turn like
the other files, she edits it herself through the same memory
tools, and the app protects it from deletion. Edit the files
anytime.

## Agent mode

Sky is an agent, not just a chatbot: when you give her a goal she
breaks it into steps and uses her tools autonomously until it is
done — verifying her own results before declaring it complete, and
retrying when a tool errors. Destructive actions (deletes) are
**confirmation-gated in the chat thread**: she asks "Should I delete
X? This cannot be undone.", and the backend blocks the delete until
you reply yes — a random "yes" elsewhere grants nothing. She also
**initiates**: every fresh
session opens with her proactive briefing (open tasks, running
timers, goal progress, the day so far — looked up with her tools,
never asked permission for). Beyond memory she keeps a to-do list in
`memory/tasks.json` (structured records — title, done, due date,
priority, note — same architecture as the other trackers; a legacy
`tasks.md` auto-imports on first load) with `add_task` (optional
`due`, `priority`, `note`), `list_tasks` (status and due-range
filters, with clock-computed **OVERDUE / DUE TODAY** markers),
`complete_task`, `update_task` (reschedule/edit) and `delete_task`
tools — so she can organize your day, track commitments, and bring
open tasks up proactively, especially anything overdue or due today.
Open tasks are rendered into her context every turn. Task ids are
never reused. Her sandbox is the `memory/` directory: no shell, no
arbitrary filesystem access.

### Journaling

Sky keeps a journal in `memory/journal/entries.json` — structured
JSON records (id, date, time, author, text, tags, createdAt), the
same architecture as the other trackers; no per-day files are
written, days are rendered on demand. Authors: `Sky` for her own
thoughts, `Me` for your dictated entries. Only today's entries are
loaded into her context; everything else is read on demand. Tools:
`add_journal_entry` (optional `date` backfills a past day — a
**future** date records a schedule — and optional `tags` keep
specific events findable), `search_journal` (text/tags/author/
date-range search, for "when did I last…" questions),
`read_journal`, `list_journal_days`, `update_journal_entry` (edit
text/date/time/author/tags in place) and `delete_journal_entry`
(confirmation-gated). `journal_entries` is also
queryable via `jq_query`. Legacy day-wise markdown files are
imported into `entries.json` automatically on first load.

### Her private notebook

Sky has a private notebook at `memory/notebook.md` — her own
scratchpad, **yours-alone space granted by you**: you will never
open it, and no one but her ever touches it. She can keep secrets,
private thoughts, scratch work — anything — and use it however she
likes; the persona tells her so explicitly. It is hidden from the
memory-file injection and the index, protected from the
people-memory tools, and read only through her own `read_notebook`
/ `write_notebook` (append or overwrite) tools. Note: like
everything she reads into the chat, its contents are processed by
the Mistral API — "private" means private from you and the UI.

### Time & finance tracking

Sky tracks your time in `memory/time_entries.json` (id, start, stop
— null while a timer runs — category, tags, note, createdAt,
updatedAt) with `add_time_entry` (times are ISO local or the keyword
`now`; omit stop for a running timer), `stop_time_entry`,
`list_time_entries`, `time_summary`, `update_time_entry` (correct
start/stop/category/tags/note in place) and `delete_time_entry`.
She
tracks money in `memory/finance_entries.json` (id, type — expense or
income — amount, currency default INR, category, note, date,
createdAt, updatedAt) with `add_finance_entry`,
`list_finance_entries`, `finance_summary`, `update_finance_entry`
and `delete_finance_entry`.
Both files are app-maintained plain JSON — human-readable and
editable, never auto-injected into her context — and all
duration/money arithmetic is computed by the store (`time_summary` /
`finance_summary`), never by the model, so totals are always exact.
Both summary and list tools accept filters (`category`, `tag`,
`type`) and date ranges, and the summaries take `group_by`
(`day`/`week`/`month` — weeks start Monday), so complex questions
like "food spending by week last month" are answered exactly by the
store.

All JSON trackers have full CRUD through tools — create, read
(list/search/summary), update (in place, omitted fields unchanged,
empty note clears it) and delete (confirmation-gated) — and the
markdown memory files have full CRUD too (`save_person_memory`,
`read_memory_file`, `patch_memory_file`, `delete_memory_file`, plus
the notebook's read/write).

### HTML reports

When you ask for a report, Sky can also send it as a **file**: the
`write_report_file(filename, html)` tool writes a self-contained
one-page HTML report (inline CSS) into `reports/` (gitignored), and
she includes a `[[report:filename.html]]` marker line in her reply —
the chat renders that bubble as a **file card with an Open button**.
On Linux that opens the report in your default browser (xdg-open);
**on Android it opens an in-app WebView viewer**
(`lib/features/reports/report_view_page.dart`, JavaScript disabled —
the sanitized HTML needs none). The platform switch lives in the app
layer (app.dart) so sky_core stays pure Dart.
Filenames are slugified (no path traversal) and the HTML is
sanitized on write — scripts, iframes, event handlers and
`javascript:` URLs are stripped (best-effort regex sanitizer; the
content is model-generated, so this guards against prompt injection
through data). `<meta charset>` is preserved so ₹ renders correctly.
A marker line becomes its own bubble even if she forgets the `|||`
delimiter. Report style is guided in her prompt: **minimalist**
(clean cards, whitespace, one accent color plus red/green status),
**JetBrains Mono** font throughout (resolves via fontconfig to the
system-installed JetBrainsMono Nerd Font), and **hand-written inline
SVG charts** (bar charts for categories, line charts for trends) —
no external libraries or scripts.

### Goals & budgets

Sky tracks goals in `memory/goals.json` (id, title, kind, category,
period, target, createdAt) — a goal is a **spending limit**
("spend under ₹10,000 on food this month") or a **time target**
("10 hours of flutter per week"), weekly or monthly. Tools:
`add_goal`, `list_goals`, `check_goals`, `update_goal` (edit title/
kind/category/period/target in place) and `delete_goal`
(confirmation-gated). Progress is computed deterministically by the
store from the clock and the raw time/finance entries — never by
the model: spending shows ON TRACK / WARNING (80–100% of the
limit) / EXCEEDED; time targets show MET / ON TRACK (pace ahead of
the elapsed fraction of the period) / BEHIND, with the exact period
bounds. She offers to track a goal when you mention a budget or a
recurring target, warns you when one is close to its limit, and the
session briefing calls out anything WARNING / EXCEEDED / BEHIND.
`goals` is also queryable via `jq_query`.

She also has an always-available `calculate` tool — a safe,
pure-Dart expression evaluator (`+ - * / % ^`, parentheses,
`sqrt`/`abs`/`round`/`floor`/`ceil`/`min`/`max`) — and she is
instructed to use it for any arithmetic instead of computing in her
head.

For ad-hoc questions the typed tools cannot answer, she has a
sandboxed `jq_query(file, filter)` tool: a read-only jq filter over
`time_entries` / `finance_entries` / `journal_entries` / `tasks` /
`goals` (the file is picked by enum name,
never a path; output capped at 4000 chars; 10s timeout). jq cannot
modify data — it only reads and prints — and the binary is invoked
directly, no shell. Desktop requires `jq` on PATH; without it the
tool returns a readable error and everything else keeps working.
**Android has no jq binary and app storage is noexec**, so there the
tool runs the bundled `libjqffi.so` through dart:ffi
(`FfiJqRunner`) — jq + oniguruma + a small C shim, statically linked
into one self-contained library. See `scripts/jqffi/README.md` for
the build, licensing and the known runaway-filter limitation.

## The engine boundary

The backend is a pure engine the frontend uses through a strict
contract — the engine is reusable, the UI is changeable:

- **`application/engine.dart` — `SkyEngine`** — the full frontend
  surface, pure Dart: chat (extends `SkyBackend`), AI settings,
  session persistence, HTML reports, first-run seeding, and an
  `isLive` flag (drives the BYOK hint). Frontends import only the
  `sky_core.dart` barrel.
- **`infrastructure/mistral_sky_engine.dart` —
  `MistralSkyEngine`** — implements the contract and owns
  everything backend-ish: every store, the Mistral backend
  (rebuilt on settings changes), settings/session persistence,
  report access, memory seeding, and the jq platform switch
  (FFI on Android, system binary elsewhere).
- **`lib/main.dart` — the composition root** — the only app-layer
  file importing `sky_core_infra.dart`: resolves the data dir,
  creates the engine, seeds memory, loads the session, hands the
  engine to `SkyApp`.
- **`lib/app.dart` and `lib/features/`** — UI state only; zero
  infrastructure imports, and zero session/settings mirrors — the
  `ChatDriver` and the engine are the sources of truth (see "The
  headless CLI" section below for the driver's role). The report-open
  platform switch (WebView on Android vs external browser on Linux)
  stays in the app layer as platform UI, fed by `engine.readReport` /
  `engine.openReport`.
- **Sky's persona and memory templates ship inside the engine
  package** (`application/sky_persona.dart`,
  `infrastructure/memory_templates.dart`) so any frontend gets
  Sky's personality and first-run files by default; the engine
  factory accepts a persona override.

This is what makes the headless CLI trivial: it builds
`MistralSkyEngine` and calls the same contract methods.

## The headless CLI

- **`bin/sky.dart`** — the CLI composition root (imports
  infrastructure, like `lib/main.dart`): resolves the data dir via
  `resolveSkyDataDirCore()`, builds `MistralSkyEngine`, seeds memory,
  loads the session into a `ChatDriver`, runs `SkyCli`. One-shot
  when args are present, REPL on stdin otherwise.
- **`lib/cli/sky_cli.dart` — `SkyCli`** — a thin input/output loop
  over the contract: injected print sinks + a line stream, so tests
  drive it fully in-memory. Commands: `/new`, `/cls`/`/clear`,
  `/export [path]`, `/import <path>` (typed "yes" confirmation —
  the answer is the next input line), `/help`, `/exit`/`/quit`.
  Exit codes: 0 ok · 1 ChatFailure · 64 live engine without an API
  key (BYOK).
- **`application/chat_driver.dart` — `ChatDriver`** — the canonical
  conversation orchestration as pure Dart over the engine contract,
  and the **single source of truth for conversation state** — both
  frontends (GUI and CLI) render and drive this one object:
  synchronous user-message append (optimistic UI without a local
  mirror), serialized persist + compaction + reply flow (concurrent
  sends queue instead of interleaving), reply split into bubbles,
  append + persist. An **epoch guard** makes in-flight replies stale
  the moment `clear()`/`newSession()` runs, so a late reply can
  never repopulate a cleared conversation. Also owns
  `addSkyMessage` (BYOK hint) and `fetchBriefing` (proactive
  briefing, persisted like any message).
- **The GUI is a pure renderer over the driver** — `ChatPage` keeps
  NO message mirror: it renders `driver.session.messages` and its
  only local state is ephemeral UI (typing indicator, the
  stagger-reveal queue for the human texting rhythm, input focus).
  `SettingsPage` reads and saves AI configuration through the engine
  directly. `SkyApp` holds no session/settings mirrors and no
  persistence callbacks — only the theme preset and the report-open
  platform switch.

## Import/export (memory archives)

`infrastructure/data_transfer.dart` — a versioned JSON archive of
everything under `memory/` (`.md` + `.json`, recursive; her notebook
included). Settings (`sky_settings.json`, holds the API key) and
`sessions/` are never archived. Import validates the whole archive
before writing anything: app == "sky", version == 1, every path
relative, under `memory/`, no `..`, `.md`/`.json` only. Contained
files are replaced; others untouched. Exposed on the engine contract
as `exportData()` / `importData()`; the CLI surfaces them as
`/export` / `/import`.

## Data directory resolution

`infrastructure/data_dir.dart` (`resolveSkyDataDirCore()`) — pure
Dart, owned by the core and shared by every frontend:

1. **Portable mode** — if the working directory holds
   `sky_settings.json`, `memory/` or `sessions/`, the cwd wins
   (run-from-a-folder portability).
2. **Android** — app documents dir + `/sky`, injected by the caller
   (path_provider is Flutter-only; the CLI falls back to the cwd,
   e.g. Termux home).
3. **Linux** — `$XDG_DATA_HOME/sky` (default `~/.local/share/sky`).
4. Fallback — cwd.

`lib/storage_paths.dart` (`resolveSkyDataDir()`) is now a thin
Flutter facade that delegates to the core helper, injecting
`getApplicationDocumentsDirectory` for Android. `main.dart` and
`bin/sky.dart` both resolve through this one logic, so the GUI and
CLI always agree on where data lives.

`seedMemoryTemplates({required Directory dir})` (core infrastructure)
seeds `memory/` (agents.md etc.) on first run via `engine.seedMemory()`
— idempotent, existing files are never overwritten; both composition
roots call it at startup.

## Release signing (Android)

Release builds sign automatically when `~/android-signing-keys/sky/`
exists on the build machine (keystore + `signing.properties` live
**outside the repo**, never committed); without it the build emits an
unsigned APK. The full runbook — key generation, Gradle wiring,
backup/restore, hard rules — lives in `~/android-signing-keys/README.md`
on the owner's machine. CI builds are always unsigned by design.

## Where things live

| Path | What |
|---|---|
| `lib/main.dart` | The composition root — the only app file importing infrastructure |
| `bin/sky.dart` | The CLI composition root (same engine, headless) |
| `lib/cli/` | The headless CLI frontend (`SkyCli` — pure contract consumer) |
| `lib/app.dart` | Root widget — UI state only (theme preset); no mirrors, talks to the contracts |
| `lib/theme/` | The chosen theme's colors (`ColorScheme` roles) |
| `lib/ui/` | The component kit: tokens, primitives, components — **read `lib/ui/README.md` first** |
| `lib/features/` | Self-contained features |
| `lib/shared/widgets/` | Cross-feature widgets + domain wrappers |
| `packages/sky_core/` | Pure-Dart domain + application (contracts incl. `engine.dart`) + infrastructure (incl. `mistral_sky_engine.dart`) |
| `packages/sky_core/lib/src/domain/` | Immutable domain types (one file per concept: `journal.dart`, `finance.dart`, `time.dart`, `goal.dart`, `task.dart`, …) |
| `packages/sky_core/lib/src/infrastructure/tools/` | Per-domain tool schemas + executors (see "Backend internals") |
| `packages/sky_core/test/backend/` | Backend tool tests, one file per domain; shared fakes in `test/helpers/` |
| `AGENTS.md` | The binding rules — read before writing code |

## Choosing a visual theme

Pick the theme case by case. Then implement it the kit way (full
method in `lib/ui/README.md`): colors in `lib/theme/`, geometry in
`lib/ui/tokens.dart`, pixels in `lib/ui/components/` on top of
Material behavior primitives — screens never carry style of their
own. When the kit proves reusable, `lib/ui/` extracts into an SDK for
the next app (it is deliberately self-contained).
