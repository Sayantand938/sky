# Agent loop review: findings to work through

This reviews Sky's agent loop (`server/lib/src/application/agent_runner*.dart`) and
the OpenCode Go transport (`server/lib/src/infrastructure/engine_*.dart`). It
compares them with Claude Code (the Agent SDK page "How the agent loop works") and
OpenCode's runner (`packages/core/src/session/runner/{llm,step,retry}.ts`).
Status on 2026-12-15: `dart analyze` reports no issues and all 192 server tests pass.

**Verdict:** the loop follows the standard pattern and works correctly. It calls
the model, runs any tool calls, adds the results to the conversation, and repeats
until the model replies with text only. The items below are gaps and improvements.
Each section is in priority order. Tick items off as you finish them.

## Already fixed

- [x] The model's reasoning is sent back with its tool calls.
  `reasoning_content` is read in both streaming and non-streaming calls, and is
  attached to the assistant message that carries the tool calls.
- [x] When the model sends tool-call markup (DSML) that can't be parsed, the retry
  now adds a correction message. Before, it resent the same conversation unchanged.
- [x] An empty final answer is retried once with a "reply in plain text" message.
  If that still fails, a prepared fallback answer is returned, listing any actions
  waiting for confirmation. Before, the reply failed.

## A. Reliability (do these first)

- [x] **A1. Retry failed model calls.** `guard` in `engine_transport.dart` never
  retries, so a single 429 error, 5xx error or network failure fails the reply.
  Add a few retries with a growing delay (for example 3 attempts, respecting
  `Retry-After`). Retry only before any text has been streamed to the client.
  OpenCode does this in `runner/retry.ts`.
  Done: `withRetry` in `engine_transport.dart` retries 408/429/5xx and
  timeout/network errors up to 3 attempts with exponential delay and
  `Retry-After` support; streaming tracks whether any text reached the client.
- [x] **A2. Check why each reply stopped (`finish_reason`).** It is never read
  today.
  - On `length` (the reply hit the output token limit), send a message asking the
    model to continue concisely, at most twice. OpenCode does this
    (`llm.ts:51`, `step.ts:434`). Today a tool call cut off this way only shows
    up as "Tool arguments were not valid JSON".
  - On `content_filter` or an unknown reason, fail with a clear `ReplyException`.
  Done: both streaming and non-streaming responses surface `_finish_reason`;
  length truncation retries twice, discards truncated tool calls, and joins the
  continuation; `content_filter`/unknown reasons throw clear errors.
- [x] **A3. An empty reply while tools are still allowed fails straight away**
  (`agent_runner_loop.dart:205`). Retry it once with a message, the same way the
  empty final answer is handled.
  Done: an empty reply with tools allowed retries once with a system message,
  then fails with the existing empty-reply error if it repeats.

## B. Loop improvements

- [x] **B1. Correction messages point at a reply the model can't see.** When a
  reply is malformed or empty, it is dropped and a system message then says "your
  previous response…". Either add the bad reply to the conversation as an
  assistant message before the correction, or reword the correction. Also stop
  adding the same correction twice when a second retry happens.
- [x] **B2. A turn that only writes ends the loop.** It returns backend receipts
  and the model gets no further turn. Neither Claude Code nor OpenCode does this.
  It breaks compound requests ("add X, then show my total") and drops any text the
  model wrote alongside the write calls. One option: return receipts only when the
  model wrote no text with its calls. This is a product decision, and AGENTS.md
  currently requires the current behaviour, so update AGENTS.md if you change it.
- [x] **B3. Tool results get too little space in early rounds.** Round 0 gets
  `40000 / 6 ≈ 6.6k` characters in total, split across its calls. Three parallel
  reads get about 2.2k characters each, not the 8k per-result limit.
  - Consider keeping only the per-result limit and treating the 40k total as a
    hard stop, instead of dividing it across rounds in advance.
  - Truncation also cuts JSON partway through. Dropping whole rows is better
    (`query_data` already does this with its row limit).
- [x] **B4. The same destructive action can be parked twice** if the model asks
  for it again in a later round. Skip repeats with the same tool and arguments
  within one run.
- [x] **B5. Non-streaming calls read only `reasoning_content`, not `reasoning`**,
  while streaming calls read both. Make them match.
- [x] **B6. System messages in the middle of the conversation** (the budget
  message and the correction messages). DeepSeek accepts them, but other
  providers may not. OpenCode adds an assistant message instead for its last-step
  prompt. Low priority while the model is fixed.

## C. Analysis quality (prompt and tool-description changes only)

- [x] **C1. The `query_data` description says "Use describe_schema first"**
  (`sql_guard.dart:255`). The schema summary is already in the system prompt, so
  this wastes a round. Change it to: "The schema is in the system prompt; call
  describe_schema only if you need columns or indexes not listed there."
- [x] **C2. Add 2–3 example queries to the system prompt:**
  - weekly totals bucketed by UTC timestamp,
  - this month compared with last month,
  - top categories by spend.
- [x] **C3. Make the "prefer finance tools over raw SQL" rule specific**
  (`engine_support.dart:96`). Simple lookups should use `finance` operations.
  Comparisons, trends and anything grouped more than one way should use one
  `query_data` query, not several `list`/`summarize` calls in a row.
- [x] **C4. Optional: add more totals to the snapshot.** Last month's and this
  week's totals would let the most common comparisons finish with no tool calls.
  Only add totals the server computes; never give the model raw rows to add up.

## D. Logging

- [x] **D1. Save each run's stats line.** `formatRunLog` only prints to stdout, so
  there is no record of how many rounds real turns take. Write it to a log file or
  a `runs` table, so you can check whether C1–C4 actually reduce rounds and
  response time.

## E. Known gaps that are fine for now

- When the client disconnects, the run keeps going, on purpose, so the exchange
  is still saved. There is no stop button. Revisit if long runs become common.
- When a tool times out, its work keeps running in the background, because Dart
  futures can't be cancelled. Its result is thrown away.
- The limits (6 rounds, 12 tool calls) are much lower than coding agents use on
  purpose. They are enough for finance, timer and analysis requests.

## Background: how many model calls each kind of request needs

- Recording and logging: 1 call, then backend receipts. No loop needed.
- Common totals: answered from the snapshot with no tool calls.
- One-off analysis: 1 `query_data` call, then the answer (2 calls in total).
- Open-ended analysis ("why was October expensive?", "anything unusual?") needs
  the loop because each query depends on the last result. Usually 3–6 rounds.
- Keep the bounded loop for the cases that need it. The gain comes from making
  most turns finish in 1–2 calls (snapshot plus one good SQL query), not from
  removing the loop.
- SQL should do all the arithmetic; the model only explains the results.

## Re-check on 2026-12-15 (17:36)

Checked with `dart analyze` (no issues) and `dart test` (210 passing, also under
`TZ=America/New_York`). 13 items are done and B3 is partly done (`[~]`). These
points are still open:

- [x] **R1. Truncation still cuts JSON partway through** (B3, second half).
  `_truncate` slices the result string at the character limit. The hard-stop
  budget is done.
- [x] **R2. Text streamed during a length continuation can differ from the saved
  text.** `_joinContinuation` may insert a space between the two parts, but the
  client receives both parts with no space. The saved reply is correct; only the
  live view can show two words joined together.
- [x] **R3. Every unexpected `finish_reason` fails the reply.** Anything other
  than `stop`, `tool_calls` or `length` throws, which is correct for DeepSeek's
  `insufficient_system_resource`. A provider sending the legacy `function_call` or
  an Anthropic-style value such as `end_turn` would also fail. Treat
  `function_call` like `tool_calls`; log and accept other values when the reply
  has content.
- [x] **R4. Retries can take a long time.** Errors without an explicit status
  default to 502, so timeouts and connection failures are retried. That's correct,
  but with a 120 s request timeout and 3 attempts a stalled provider can hold a
  reply for about 6 minutes. A shorter timeout on retries, or an overall time
  limit, would prevent that. An "empty reply" parse error is also retried as a
  502; that's harmless.
- [x] **R5. The weekly SQL example uses `%Y-%W`.** That gives week 00 at the
  start of January and splits a week that crosses New Year. Fine as an example; if
  exact year-boundary weeks matter, bucket by the Monday date with
  `date(occurred_at, 'weekday 0', '-6 days')` instead.

## Re-check on 2026-12-15 (17:46)

All R1–R5 are done. `dart analyze` reports no issues and `dart test` passes all
214 tests, also under `TZ=America/New_York`. Nothing is open in this review.

Notes:

- Text-only stop reasons that Sky doesn't recognise (anything other than
  `content_filter`) are now accepted silently when the reply has content.
  Consider logging the raw value so new provider stop reasons show up in
  `runs.log`.
- The streamed joiner compares the first raw chunk, but the saved text compares
  the trimmed content. If a continuation starts with a blank line, the live view
  shows the blank line while the saved reply has a single space. This is
  cosmetic.
- The 3-minute limit applies to each model call. A full run (up to 7 calls plus
  continuations) has no overall limit.

## Re-check on 2026-12-15 (17:57)

`dart analyze` reports no issues and `dart test` passes all 217 tests, also under
`TZ=America/New_York`. The only new change is a `calculator` tool
(`infrastructure/calculator_tool.dart`, registered in `bin/server.dart:58`, and
mentioned in the system prompt). Its parser is safe: no eval, a 500-character
limit, a nesting limit of 32, and errors for division by zero and results that
aren't finite. It has tests.

- [x] **K1. Whole-number results can wrap silently.** The parser keeps integer
  literals as Dart `int` (64-bit), so `9223372036854775807 + 1` or a large
  multiplication wraps to a wrong value that still looks valid. Parse every
  literal as `double`, or check for overflow on `+ - *`.
- [x] **K2. The prompt pushes an extra round onto every numeric answer.**
  "Use the calculator tool for … verifying totals before stating them",
  together with "verify tool results", invites one more model call after
  numbers that SQL or the snapshot already computed exactly. That conflicts with
  the 1–2-call goal (C1–C4). Suggested wording: "Compute totals and percentages
  in the SQL query itself when possible; use calculator only for arithmetic on
  numbers you already have that no tool computed."
- [ ] **K3. Earlier notes still open (optional):**
  - Unrecognised stop reasons on replies with text are not logged.
  - There is no overall time limit for a whole run.

## Re-check on 2026-12-15 (18:06)

K1 and K2 are done. The limits were also changed: per-result cap 16,000
characters, total cap 80,000, snapshot cap 3,000. Rounds and calls stay at
6 / 12. `dart analyze` reports no issues and `dart test` passes all 221 tests,
also under `TZ=America/New_York`.

Still to do:

- [ ] **L1. Do a real-usage run.** `server/data/runs.log` doesn't exist yet. Use
  Sky for real, then check rounds per turn, latency and `budgetExhausted`.
- [ ] **L2 (minor). The snapshot is cut mid-line when it goes over 3,000
  characters** (`engine_support.dart:256`). Dropping whole document or transaction
  lines from the end would be cleaner.
