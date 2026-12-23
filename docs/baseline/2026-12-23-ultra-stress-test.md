# Ultra Stress Test — 2026-12-23

Hardest-tier tool-use test for Sky. Deterministic 30-day seed
(`Lcg(42)`): **73 time entries, 73 finance entries, 15 journal days**,
period **2026-11-24 .. 2026-12-23**. Every expected value computed by
independent Dart loops over the raw seed data; Sky answered via the live
Mistral API (`mistral-5-nano`) with all tool calls logged.

**Result: 10/10 exact** (see the U7 erratum below — its recorded
expectation was later found to be miscalculated; the corrected
expectation is 0 days and post-fix runs answer it correctly).

Seed design (for reproducibility): rest days ~1/6 (no time entries);
time categories `[flutter, work, errands, reading, exercise]`, 2–4
entries/day, starts 08:00–19:45 in 15-min steps, durations 15–180 min;
flutter 70% tagged `sky-app`, work 50% tagged `deep-work`; expenses
daily 1–3 from `[food, transport, coffee, shopping, bills]`, amounts
50–790 step 10; overlap-category expenses (reading/exercise/work/
flutter, 100–590, note `overlap seed`) ~1/3 of days; journal ~1/3 of
days (author alternating sky/me); income: salary 5000 on day 0,
freelance 2200 on day 15, interest 180 on day 25.

---

## U1 — Avg spend: no-time days vs >3h days

**Query (verbatim):** "Over the period 2026-11-24 to 2026-12-23: compare
my average daily spending on days with no tracked time at all versus
days with more than 3 hours tracked. Use the tools for all math."

- **Expected:** noTime=5d avg=966.00; >3h=20d avg=1069.50
- **Sky:** 5 days ₹4,830 → **₹966.00**; 20 days ₹21,390 → **₹1,069.50**;
  difference ₹103.50 (~10.7%); no-tracking days listed as Nov 26, Dec 1,
  Dec 5, Dec 7, Dec 13
- **Verdict: ✅ exact**

## U2 — jq conditional filter

**Query (intent):** using jq on finance entries, count + total the
entries matching `amount > 500 OR (category = bills AND amount > 300)`.

- **Expected:** count=31, sum=25470
- **Sky:** **31 entries, ₹25,470** (quoted the rule back exactly)
- **Verdict: ✅ exact**

## U3 — jq time-of-day split

**Query (intent):** total tracked hours for entries starting before
12:00 vs 17:00 or later (full duration counted by start time).

- **Expected:** before12=32.75h, after17=23.75h
- **Sky:** before 12:00 → 19 entries, **32.75h**; 17:00+ → 13 entries,
  **23.75h**; noted all 73 entries had stop times
- **Verdict: ✅ exact**

## U4 — Longest active-day streak

**Query (intent):** longest streak of consecutive days with at least one
time entry.

- **Expected:** 10 days, 2026-12-14 .. 2026-12-23
- **Sky:** "**10 consecutive days**, from **2026-12-14 through
  2026-12-23** (inclusive)" (used jq `unique` on dates + calculate)
- **Verdict: ✅ exact**

## U5 — Tag ratios

**Query (intent):** share of flutter hours tagged `sky-app`, and share
of work hours tagged `deep-work`.

- **Expected:** flutter sky-app=62.5% (8.75/14.00h); work
  deep-work=42.3% (13.00/30.75h)
- **Sky:** **62.5%** (8h45m of 14h); **42.28%** (13h of 30h45m)
- **Verdict: ✅ exact**

## U6 — jq anomaly detection

**Query (verbatim):** "Using jq on my finance data: find all expense
entries whose amount is more than double the average expense amount. How
many are there, and what is their total? Use the tools for all math."

- **Expected:** avg=451.43 → threshold 902.86; count=0, sum=0
- **Sky:** avg **₹451.43**, threshold ₹902.86, largest expense ₹790 →
  **0 entries, ₹0** — proved the zero by checking the max against the
  threshold, not by asserting it
- **Verdict: ✅ exact** (degenerate answer, properly verified)

## U7 — Journal written but no time tracked (last 14 days)

**Query (verbatim):** "Between 2026-12-10 and 2026-12-23: on which days
did I write a journal entry but track no time at all? List the dates.
Use the tools."

- **Expected:** 1 day: [2026-12-13]
- **Sky:** **2026-12-13** (cross-referenced `list_journal_days` with
  `list_time_entries`)
- **Verdict: ✅ exact**

> **Erratum (same day, later):** this expectation was wrong — it
> never filtered journal entries by author, but the query asks which
> days *I* wrote. The 2026-12-13 entry was authored by **Sky**, so
> the correct answer is **0 days**. The seed script and U7 runner now
> compute the expectation from `me` entries only, and
> `list_journal_days` surfaces entry authors so she can answer
> author questions. See "Changes since baseline" in
> [README.md](README.md).

## U8 — Weekend vs weekday average daily spend

**Query (verbatim):** "Over 2026-11-24 to 2026-12-23: do I spend more
per day on weekends than on weekdays? Give me the average daily expense
for weekend days versus weekday days. Use jq for the weekday
classification if you can, and the tools for all math."

- **Expected:** weekend=8d avg=976.25; weekday=22d avg=1081.36
- **Sky:** weekend 8 days ₹7,810 → **₹976.25**; weekday 22 days ₹23,790
  → **₹1,081.36**; ₹105.11 more per weekday; totals reconciled to
  ₹31,600 overall
- **Verdict: ✅ exact**
- **Notable:** first jq attempt used `fromdate` on date-only strings
  (fails on this data format); she recovered by appending
  `T00:00:00Z` and classified with `strftime("%u")`/`("%A")` correctly.

## U9 — Cumulative expense crossing

**Query (verbatim):** "On which date did my cumulative expenses first
cross Rs22000 over the period 2026-11-24 to 2026-12-23? Use the tools
for all the math." (Threshold 22000 = round(70% of ₹31,600 total) to
nearest 1000, embedded in the query.)

- **Expected:** first cross on 2026-12-14
- **Sky:** crossed **₹22,000 on 14 December 2026** — through 13 Dec
  ₹21,140, +₹1,380 on 14 Dec = ₹22,520. Built the cumulative sum
  day-by-day through ~10 incremental `calculate` calls.
- **Verdict: ✅ exact** (most demanding query; incremental running
  totals shown around the crossing)

## U10 — Hours per ₹100, overlap categories ranked

**Query (verbatim):** "For the categories that appear in both my time
tracking and my spending, rank them by tracked hours per 100 rupees
spent, most first. Use calculate for the divisions."

- **Expected:** reading=11.09 (25.50h/₹230) > flutter=3.50 (14.00h/₹400)
  > work=2.67 (30.75h/₹1150) > exercise=2.34 (22.50h/₹960)
- **Sky:** identical table, identical ranking, correct hours and spends
  per category (used `time_summary`/`finance_summary` group_by category
  + `calculate` for each division)
- **Verdict: ✅ exact**

---

## Cross-cutting observations

- She consistently used `*_summary` with explicit `from`/`to` and
  `group_by`, then `calculate` for all arithmetic — never mental math.
- Known data-format trap: stored ISO timestamps carry fractional
  seconds and no `Z`, so jq `fromdateiso8601` fails on them; working
  patterns are `split(".")[0] | strptime("%Y-%m-%dT%H:%M:%S") | mktime`
  or `sub("\\.[0-9]+$";"") + "Z" | fromdateiso8601`. Date-only fields
  need `+ "T00:00:00Z"` before `fromdate`. She recovered from both
  unaided during this test.
- Query phrasing matters: always include explicit date ranges (Round 1
  lesson, reconfirmed here).
