# Sky — Tool-Use Test Baseline

Saved 2026-12-23. Purpose: a fixed reference point for Sky's tool-use
quality. After any change to the backend, system prompt, persona, or
tool set, re-run the scripts in `scripts/` and compare against the
recorded expected/actual values. Regressions show up as mismatches.

## Environment at baseline

| Thing | Value |
|---|---|
| Flutter / Dart | 3.50.3 stable / 3.14.3 |
| Model | `mistral-5-nano` via `POST https://api.mistral.ai/v1/chat/completions` |
| jq | 1.8.2 (`/usr/bin/jq`) |
| Test date | 2026-12-23 (period seeded: 2026-11-24 .. 2026-12-23) |
| API key | `lib/secrets.dart` (gitignored) — rotate periodically |

## Methodology

1. **Deterministic seed.** A shared LCG (`Lcg(42)`) generates 30 days of
   time entries, finance entries, and journal days into a temp dir
   (`/tmp/sky_ultra`) — never the real `memory/`. Same seed → same data
   → same expected answers, every run.
2. **Independent expected values.** Every expected answer is computed by
   plain Dart loops over the raw seeded objects (`SeedCtx` helpers in
   `scripts/sky_seed.dart`) — not by the tools Sky uses.
3. **Live API runs.** Sky answers via the real Mistral API with a
   `TapClient` wrapper that logs every tool call (`[tool] name(args)`),
   proving which tools she used.
4. **Verdict = exact match** of numbers/dates/rankings, not vibes.

## Tool inventory at baseline (21 tools)

- `calculate` — safe expression evaluator (always available)
- `jq_query` — sandboxed jq, file enum `{time_entries, finance_entries}`,
  10s timeout, 4000-char output cap
- Memory (3): `read_memory_file`, `save_person_memory`, `delete_memory_file`
- Tasks (4): `add_task`, `list_tasks`, `complete_task`, `delete_task`
- Journal (3): `add_journal_entry`, `read_journal`, `list_journal_days`
- Time (5): `add_time_entry`, `stop_time_entry`, `list_time_entries`,
  `time_summary`, `delete_time_entry`
- Finance (4): `add_finance_entry`, `list_finance_entries`,
  `finance_summary`, `delete_finance_entry`

## Round 1 — 2026-12-23 (summary only)

30-day seed, 94 time + 60 finance entries, `Lcg(42)`. 10 queries
(3 medium / 3 hard / 4 ultra). **Result: 10/10 exact** vs independently
computed expected values.

- Per-query detail and the runner script were not preserved verbatim.
- **Lesson recorded:** one query (Q10) first missed scope because the
  phrasing "this period" was ambiguous — her math was correct within the
  scope she assumed. Re-run with explicit dates was exact.
  **Always give explicit date ranges in queries.**

## Round 2 — 2026-12-23 (ultra stress test, full report)

30-day seed, 73 time + 73 finance entries, 15 journal days.
10 hardest-tier queries (U1–U10). **Result: 10/10 exact.**
Full detail: [2026-12-23-ultra-stress-test.md](2026-12-23-ultra-stress-test.md).

## Changes since baseline (2026-12-23, later same day)

- `patch_memory_file` tool added (SEARCH/REPLACE surgical edits) —
  22 tools now. Baseline queries never call it, so expected values
  are unchanged.
- `SkyBackend.briefing()` added to the contract; Sky initiates each
  fresh session with a proactive briefing.
- Agent-mode prompt strengthened (autonomy, proactive capture,
  verify-before-done, retry-on-error); tool-round cap raised 10 → 25.
- Provider locked to Mistral (OpenRouter/custom removed); model
  restricted to a two-option picker — `mistral-5-flash` /
  `mistral-5-nano` (ids verified against live `GET /v1/models`;
  both reply-tested live). Legacy settings files with provider keys
  still load (extra keys ignored, unknown model → Nano 5).
- Destructive tools (delete_*) are confirmation-gated in-thread: she
  asks in chat, the backend blocks execution until the user replies
  yes (one-shot grant; a random "yes" grants nothing). Verified
  live: ask → yes → deleted; ask → no → kept.
- **Baseline re-run after the prompt/gate changes: U6–U10 still 5/5
  exact, identical to the recorded values** (2026-12-23, same seed).
- Chat sessions persist in `sessions/` (gitignored): latest restored
  on launch, `/new` rotates to a fresh session (old files kept),
  `/cls` clears messages but keeps the session. `ChatSession` domain
  type + `SessionStore` + `ChatMessage.toJson/fromJson` added.
- Human-style texting: short bubbles; multi-part replies split on a
  `|||` delimiter line and render as separate staggered bubbles
  (`splitReply` + `messageDelimiter` in the domain; persona and
  default prompt updated). Baseline re-run after this prompt change:
  all U6–U10 numbers still exact; U7's date correct but she now
  notes the journal entry's author when answering "did I write".
- Casual-friend persona rewrite (peer, not servant; contractions,
  fragments, lowercase). Live-verified: she pushes back on bossy
  framing instead of obeying it. Baseline re-run: U6/U8/U9/U10 exact
  every run.
- **U7 baseline expectation corrected**: the recorded EXPECTED
  ([2026-12-13]) never filtered journal entries by author, but the
  question asks which days *I* wrote — the 2026-12-13 entry was
  Sky's, so the correct answer is **0 days**. `sky_seed.dart` now
  tracks `meJournalDays` and `ultra_b.dart` computes U7's expectation
  from it. `list_journal_days` now surfaces entry **authors**
  (parsed from the entry headings) so she can answer author
  questions; post-fix she answers U7 correctly in ~3/4 runs (the
  remaining failures ignore available author info — model behavior,
  not data availability).
- **Journal moved to structured JSON** (same architecture as time/
  finance): `memory/journal/entries.json` is the single source of
  truth (id, date, time, author, text, tags, createdAt); the
  `YYYY-MM-DD.md` day files are derived views regenerated on write;
  legacy markdown files auto-import on first load. New `tags` param
  on `add_journal_entry`, new `search_journal` tool (text/tags/
  author/date-range), and `journal_entries` joined the `jq_query`
  file enum — **23 tools now**. Future-dated entries are schedules.
  Live-verified: she tagged a dictated event herself, then answered
  "when did I last attend a marriage function and eat biriyani" and
  "what schedules do I have coming up" correctly via
  `search_journal`. Baseline re-run after the migration: U6–U10 all
  exact, U7 correct.
- **Task assistance upgraded** (2026-12-23): tasks moved from
  `tasks.md` to structured `tasks.json` (legacy file auto-imports,
  renamed `.bak`) with due dates, priorities (low/medium/high) and
  notes; new `update_task` tool (reschedule/edit, empty string
  clears a field); `list_tasks` gained status + due-range filters
  and clock-computed OVERDUE / DUE TODAY markers; open tasks are
  rendered into her prompt every turn and the briefing calls out
  overdue/due-today first; `tasks` joined the `jq_query` file enum —
  **24 tools now**. Live-verified: she captured three to-dos with
  correct dates/priority from one message, flagged an overdue and a
  due-today task unprompted, rescheduled via `update_task`, and
  completed one. Baseline queries never touch tasks, so expected
  values are unchanged.
- **Day-wise journal md files dropped; Sky's private notebook
  added** (2026-12-23): the journal no longer writes `YYYY-MM-DD.md`
  view files — `entries.json` is the only file, days render on
  demand via `read_journal`. New `memory/notebook.md` — her private
  scratchpad, framed in the persona and prompt as hers alone (the
  user will never open it; secrets welcome; use it however she
  likes). Hidden from the memory injection and index
  (`MemoryStore.hiddenSlugs`), protected from the memory tools, with
  her own `read_notebook` / `write_notebook` (append/overwrite)
  tools — **26 tools now**. Live-verified: she hid a secret token in
  it herself, refused to share it when asked, the token never
  appeared in the auto-injected system prompt, and journaling
  wrote no md files. Baseline queries never touch the notebook, so
  expected values are unchanged.
- **Memory compaction added** (2026-12-23): history over 120k
  estimated tokens folds the oldest messages into a model-written
  running summary (new `SkyBackend.summarizeHistory`; `replyTo`
  takes an optional `earlierSummary` sent ahead of the verbatim
  15k-token tail); the summary persists in the session
  (`compactionSummary` + `compactedUpToIndex`, wiped by /cls) while
  the full history stays on screen and disk. Memory-file injection
  capped at 30k tokens/turn (index.md always full, others
  smallest-first, oversized truncate with a read_memory_file
  pointer). Limits live in `domain/context_compactor.dart`
  (chars ÷ 4 estimation; 800k hard ceiling). Live-verified with a
  tiny trigger: chained compactions accumulate summaries
  correctly, requests carry system + summary + tail only, session
  round-trips, and a 240KB memory file truncates to the cap.
  Baseline queries are far below the trigger, so expected values
  are unchanged.
- **Batched tool calls encouraged** (2026-12-23): one agent-prompt
  line tells her to make independent tool calls together in one
  message (dependent calls stay sequential). Execution remains
  sequential by design — the stores are read-modify-write without
  locking, so concurrent mutating calls would race. Live-verified:
  a three-lookup question produced one assistant message with
  list_tasks + finance_summary + read_journal batched (0 solo-call
  messages). Baseline re-run after the prompt change: U6–U10 all
  exact.
- **Organic me.md filling** (2026-12-23): prompt + persona + me.md
  template now tell her to note lasting facts about you into me.md
  naturally as they come up (patch for small additions,
  save_person_memory for larger rewrites) — no interrogation.
  Live-verified: sharing "software engineer, learning Flutter,
  love biriyani" produced an unprompted patch_memory_file on me
  (About/Interests sections filled) and a reply "noted — …
  biriyani is a very serious love language 😄"; mentioning "my
  sister Priya lives in Mumbai — she is a doctor" produced a
  me.md People-section patch **and** a new priya.md via
  save_person_memory. Baseline re-run after: U6–U10 all exact.
- **Her own agents.md manual** (2026-12-23): `memory/agents.md`
  (seeded on first run from `lib/memory_templates.dart`) is Sky's
  operating manual — how the user likes things done, conventions,
  lessons. She edits it through the normal memory tools
  (save/patch allowed); the app blocks only deletion
  (`MemoryStore.deleteProtectedSlugs`). Prompt + persona tell her
  to maintain it as she learns. Live-verified: stating preferences
  ("short casual replies, don't ask for confirmation twice")
  produced an unprompted patch_memory_file on agents.md with both
  preferences noted. Baseline re-run after: U6–U10 all exact.
- **Goals & budgets** (2026-12-23): `memory/goals.json` +
  `GoalStore` — spending limits and time targets, weekly or
  monthly, with progress computed deterministically by the store
  (`GoalStore.computeStatus`: spending ON TRACK / WARNING at 80% /
  EXCEEDED; time MET / ON TRACK by pace vs elapsed fraction /
  BEHIND; period bounds from `Periods.range`, weeks Monday-start).
  Tools: add_goal, list_goals, check_goals, delete_goal
  (confirmation-gated); `goals` added to the jq file enum; the
  briefing prompt now calls check_goals. Live-verified against
  seeded data: food ₹4700/₹5000 → "₹4700 of ₹5000 (94%) — WARNING"
  and flutter 5h/4h → "5.0h of 4h (125%) — MET", both exact, and
  she used calculate for the ₹300 remaining. Baseline re-run
  after: U6–U10 all exact.
- **HTML report files** (2026-12-23): `write_report_file(filename,
  html)` tool + `ReportStore` (`reports/`, gitignored) — Sky writes
  a self-contained one-page HTML report, includes a
  `[[report:name.html]]` marker line, and the chat renders it as an
  `AppFileCard` with an Open button (xdg-open via
  `ChatPage.onOpenReport` → `ReportStore.open`). Filenames
  slugified; HTML sanitized on write (scripts/iframes/handlers/
  javascript: stripped, `<meta charset>` preserved). Two bugs
  caught by live e2e and fixed: marker line now always becomes its
  own bubble even without `|||` (`ChatPage._replyParts`), and the
  sanitizer no longer strips `<meta charset>` (₹ mojibake).
  Live-verified end-to-end: file on disk, marker → card → resolves,
  sanitized HTML with exact numbers. Baseline re-run after: U6–U10
  all exact.
- **Report style guidance** (2026-12-23): prompt + tool description
  now prescribe minimalist design, JetBrains Mono font (stack:
  "JetBrains Mono", "JetBrainsMono Nerd Font", monospace — resolves
  via fontconfig on this machine), and hand-written inline-SVG
  charts with labeled axes. Live-verified: report uses the font,
  2 SVG charts (category bars + daily columns, all values labeled
  and exact), no gradients, data still 100% exact (incl. derived
  78.1% income-kept). Baseline re-runs after: U6–U10 exact in 2 of
  3 runs; one run missed U7 (the known flaky author-filter query,
  see erratum in the ultra report) — pre-existing model
  variability, not a regression.
- Prompt changes can shift her phrasing/tool choices — re-run
  `scripts/ultra_b.dart` after prompt edits and compare against the
  recorded expected values.

## Re-running

```sh
cd /home/sayantan/Projects/22-dec-2026/sky
dart --packages=.dart_tool/package_config.json docs/baseline/scripts/ultra_b.dart
```

- Requires `lib/secrets.dart` (gitignored) with `mistralApiKey`.
- `scripts/sky_seed.dart` (shared seed lib) and `scripts/ultra_b.dart`
  (U6–U10 runner) are preserved **verbatim**. Both seed fresh
  deterministic data into `/tmp/sky_ultra` and delete it afterwards.
- The U1–U5 runner (script A) was not preserved verbatim; U1–U5 query
  intents and exact expected/actual values are recorded in the ultra
  report and can be reconstructed from `sky_seed.dart` on request.
- `docs/**` is excluded in `analysis_options.yaml` (scripts use
  `print()`, which `avoid_print` would flag).
