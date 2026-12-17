# DOGFOOD.md — Sky UX dogfood sessions

## Baseline register (read this before every dogfood run)

This file is the dogfood baseline log. Protocol for every run:
1. Read this register first; re-test every item marked Open or Fixed-pending.
2. Append a new dated session section below; update statuses here:
   Open → Fixed <date> (code/tests green) → Verified <date> (seen working in-app on a run)
   / No longer reproduces / Won't fix (reason). Never delete rows.

| ID | Finding | Severity | Status | First seen |
|---|---|---|---|---|
| SKY-01 | Empty state doesn't teach the core job (INR ledger, timers, SQL summaries) | Major | Fixed 2026-12-17 (example prompts added), pending re-dogfood | 2026-12-17 |
| SKY-02 | Stale "Message is required." error persists after typing valid text | Minor (bug) | Fixed 2026-12-17, pending verification | 2026-12-17 |
| SKY-03 | `/new` undiscoverable (only in Settings; typing "/" shows no hint) | Minor | Fixed 2026-12-17 (empty-state caption), pending verification | 2026-12-17 |
| SKY-04 | Expense recorded Uncategorized despite obvious category, needs extra turn to tag | Minor | Fixed 2026-12-17 (core deterministic inference + tests), pending verification — re-test by sending "Spent ₹250 on lunch, cash" | 2026-12-17 |
| SKY-05 | Composer disabled while reply pending (cannot draft next message) | Minor | Fixed 2026-12-17, pending verification | 2026-12-17 |
| SKY-06 | No autofocus at launch; focus not returned after Say-hello reply | Minor | Fixed 2026-12-17, pending verification | 2026-12-17 |
| SKY-07 | Header count lags pending message; "Online" unexplained | Minor | Count fixed 2026-12-17 pending verification; "Online" word kept for web parity (semantics label added instead) — re-decide next run | 2026-12-17 |
| SKY-08 | Send button looks enabled when composer empty | Polish | Fixed 2026-12-17 (dims when empty, still tappable to show error), pending verification | 2026-12-17 |
| SKY-09 | Locked model pill looks like a dropdown selector | Polish | Fixed 2026-12-17 ("Locked" caption), pending verification | 2026-12-17 |
| SKY-10 | Model reply can end mid-thought without closing punctuation | Polish | Open (model-side) | 2026-12-17 |
| SKY-11 | Model selector: switch between DeepSeek V4.1 Flash 1214 (high) and Muse Ember 1.1 (xhigh) from Settings | Feature | Verified live 2026-12-17 (Flutter dropdown + React dropdown; live sends answered on both models; web rects not re-recorded) | 2026-12-17 |
| SKY-12 | Painting exception 'string is not well-formed UTF-16' in message list during streamed emoji reply (observed in flutter run logs 2026-12-17, app survives) | Minor | Open — investigate delta surrogate splitting | 2026-12-17 |

## 2026-12-17 — Flutter desktop, agent-driven (Marionette)

- **Build:** git `48dd18c`, `flutter run -d linux` (debug), window 1440×810
- **Surface:** Flutter only. Web app and Android not covered this session.
- **Data:** isolated scratch DB (`XDG_DATA_HOME=/tmp/opencode/sky-dogfood-data`, deleted after).
  Live DB sha256 verified before/after — unchanged. Note: the OS keyring is shared, so the
  saved OpenCode Go API key was present; a brand-new device with no key saved was not tested.
- **Driver:** AI agent via Marionette (keys/semantics/taps/text/screenshots, `grim` captures
  to `dogfood/2026-12-17/`). No voice, no pixel-guessing.
- **Screenshots:** `01-first-run-empty.png`, `02-chat-replies.png`, `03-settings-light.png`,
  `04-settings-system-dark.png`, `05-expense-and-category-table.png`

### Verdict

All six jobs completed; no blockers. The core loop (greet → ask → record expense → query it
back) works in seconds and the confirmations are crisp. The friction is almost all
*findability*: the app's real job (INR ledger, timers, SQL summaries) is never taught until
the bot introduces itself after a greeting, `/new` hides in Settings, and small state
signals (focus, stale validation error, message count) mislead for a few seconds at a time.

### Jobs

Jobs in the owner's words, from `README.md`'s purpose ("You send a message; Sky replies…
Type `/new` to clear"):

| # | Job | Result | Steps | Evidence |
|---|---|---|---|---|
| J1 | "Ask Sky something and get a reply" | Done | Say hello → reply; typed follow-up → bulleted reply | `02-chat-replies.png`; reply 2.8s / TTFT 1.5s (console) |
| J2 | "Use the empty-state shortcut instead of typing" | Done | Tap **Say hello** → sends `hello` immediately | 01 → 02 |
| J3 | "Log a lunch expense and see it recorded" | Done | Type `Spent ₹250 on lunch, cash`, send → `Recorded ₹250.00 expense · today 10:02` | `05-expense-and-category-table.png`; finance tool called once, 3.3s |
| J4 | "Ask where this month's money went" | Done | Type `Show my spending by category this month` → Markdown table, 1 txn, ₹250.00 | `05-…png`; 5.5s (2 model calls) |
| J5 | "Start a new chat without losing my ledger" | Done | `/new` → confirm dialog → Cancel (recovery ✓) → `/new` → Delete chat → empty state, count 0 | dialog observed live; 01 state restored |
| J6 | "Change theme and put it back" | Done | Settings → Light (desc updates to "Always uses the light theme.") → System | `03-settings-light.png`, `04-settings-system-dark.png` |
| J7 | "Understand model + API key state" | Done (read-only) | Settings cards read; key untouched | `04-…png` |

### What worked well (keep doing this)

- **Instant feedback loop:** user bubble + timestamp appears immediately, typing dots while
  waiting, reply streams in with a fade. Auto-scroll kept the newest message in view.
- **Markdown is real:** bullets, bold lead-ins, ₹ amounts, 👋 emoji, and a proper
  Category/Transactions/Total table all render cleanly in both schemes.
- **Record confirmations are exemplary:** `Recorded ₹250.00 expense · today 10:02` — amount,
  type, date, time in one line. The follow-up even volunteers "no category set — want me to
  tag it as Food?"
- **Mistake recovery is safe:** empty send is blocked with the error *inside the composer,
  where the eye already is*; a half-typed draft survived a Settings round-trip; `/new`
  confirms before deleting and its copy says exactly what survives ("Your transactions and
  timers are kept"); Cancel restores everything, focus included.
- **Settings explain themselves:** appearance description rewrites per selection, model card
  says why it's locked, API-key helper says where the key lives. Light scheme is fully
  legible (muted text included).
- **Semantics are agent-grade:** every icon button has a label, theme options expose
  checked/unchecked, 26 elements on the empty chat / 67 in Settings, all keyed.
- **No console exceptions** in the whole session.

### Findings (by severity)

#### Major

1. **The empty state doesn't teach the job.** Screen 01 says only "Ask Sky anything to get
   started." That Sky tracks INR income/expenses, runs timed sessions, and answers with SQL
   is revealed only in the greeting reply — i.e. after the user already did the one thing
   the empty state offered. A first-run user reasonably expects a generic chatbot and may
   never try "Spent ₹250 on lunch, cash". → `01-first-run-empty.png`
   - *Change:* put 2–3 tappable example prompts in the empty state (tap sends, like
     Say hello). Effort **S**. Recommendation: do this first.

#### Minor

2. **Stale validation error (bug).** After an empty-send attempt, "Message is required."
   stays visible after typing valid text (`/new`) and survives the delete-dialog Cancel —
   the composer looks invalid while holding a valid message. It cleared only on
   delete-confirm. Observed live twice; not captured to file. → clear the error on text
   change. Effort **S**.
3. **`/new` is undiscoverable in the moment.** Typing `/` in the composer shows no menu or
   hint; the command is documented only in Settings → Shortcuts. → a one-line hint under
   the composer or in the empty state ("`/new` starts a fresh chat"). Effort **S**.
4. **Expenses are recorded uncategorized by default.** "…lunch, cash" stored with no
   category ("Uncategorized" in J4's table); tagging needs an extra conversational turn.
   The bot's offer to tag it "Food" is good recovery, but the default should not silently
   lose the obvious category. → confirm/apply the suggested category at record time.
   Effort **M** (core rule).
5. **Composer is disabled while a reply streams.** Placeholder and send button grey out;
   the next thought can't be drafted during the wait (replies took 2.8–5.5s). → allow
   typing, disable only Send, or queue the draft. Effort **S–M**.
6. **Focus is inconsistent.** Composer is not autofocused at launch; after a *typed* send and
   after delete-confirm focus returns to it, but after a **Say hello** reply it does not —
   the user must click to continue. → autofocus at launch; return focus after every reply.
   Effort **S**.
7. **Header signals lag/desync.** "N messages" stays at the old count while a new user
   bubble is already visible, then jumps by 2 when the reply persists — for a few seconds
   it reads as "my message didn't save". "Online" is never explained (online to what?).
   → include pending user messages in the count, or hide the count while pending; drop or
   label the status. Effort **S**. Polish-to-minor.

#### Polish

8. Send button renders enabled (white) with an empty composer; validity only appears after
   a failed submit attempt. Dimming it when empty would match the pending state, which
   already greys correctly.
9. The locked model pill (`DeepSeek V4.1 Flash 1214` 🔒) looks like a dropdown; the lock is
   small. The card copy already explains it — a "Locked" caption would finish the job.
10. Reply bullets can end mid-thought with no closing punctuation (J1's second reply) —
    model-side, but a trailing "…" or nothing-to-fix note for the prompt.

### Passes

| Pass | Result |
|---|---|
| First run (empty DB) | Done — see finding 1; Say hello teaches by doing |
| Mistakes | Done — empty send blocked inline; draft survives navigation; Cancel recovers |
| Interruptions (quit mid-edit) | **Not tested** |
| Keyboard only | Partial — focus/scroll behaviour observed above; Tab order not drivable via Marionette keys tested here; `/` hint absence confirmed |
| Viewports | **Not tested** — 1440×810 only; narrow-window behaviour unknown |
| Every scheme | Done — System (dark) + forced Light both legible; Dark preset not separately forced |
| Content extremes | Partial — ₹, emoji, a 55-char user message, counts 0/2/4/6 (no "1 messages" case seen; pair-counting may hide it). No RTL, no long-list scrollback test |
| Repetition | Done — Say hello ×2, `/new` ×2 (cancel + confirm); nothing wore thin in 2 rounds |
| Semantics | Clean — labels + checked states everywhere; dialog buttons are the only keyless controls (matched by text) |
| Across surfaces | **Not tested** — web oracle not driven this session |

### The agent's experience (tooling notes, not app findings)

- Marionette key/semantics targeting was first-try accurate for every step; 100% of jobs
  were drivable without screenshots for navigation, screenshots only for verification.
- Two traps for future agents: (1) animations — reply fade-in, theme crossfade with sliding
  pill, composer resize — mean an instant screenshot can catch a grey mid-transition frame;
  always re-shoot after settling. (2) Message keys carry a `pending-reply` suffix that swaps
  to stable IDs on persist; never cache keys across a send.
- `get_logs` is unavailable (no log collector configured); the `flutter run` console had to
  serve instead — it was enough (reply latencies above are from it). Enabling
  `marionette_logging` would close this gap.
- Dialog actions (`Delete chat`, `Cancel`) have no `ValueKey`s — matched by text. Fine at
  this size; keying dialogs would make agent runs fully key-addressed like the rest.

### Recommendations, in order

1. Example prompts in the empty state (finding 1) — S.
2. Clear the composer error on typing (finding 2) — S.
3. Surface `/new` where the user is: composer hint or empty-state caption — S.
4. Category at record time: apply/confirm the obvious category instead of "Uncategorized" — M.
5. Let users draft during streaming; autofocus + consistent focus return — S–M.
6. Header count/status honesty while pending — S.

### Not tested / limits of this session

Web surface, Android, narrow windows, Tab-order keyboard walk, quit-mid-edit recovery,
API-key edit/save flow (deliberately untouched), timer/focus-session job, hundred-message
scrollback, RTL. Replies came from the live model via the device keyring key; phrasing
(example bullets, greeting) varied between runs — treat copy observations as tendencies.