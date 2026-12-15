# Sky Benchmark Plan
Date: 2026-12-10
Updated: 2026-12-15
Owners: Ananya Rao, Kabir Rao

## Goal
Measure how reliably Sky answers multi-step questions over seeded finance, timer and document data. The canonical dataset lives at /tmp/sky-bench/canonical/ and is rebuilt by /tmp/sky-bench/seed.py.

## Dataset domains
1. **Finance** — transactions table plus active_transactions view; integer paise; soft-deleted rows excluded from active analytics.
2. **Timer** — sessions table with categories, tags and ISO UTC timestamps; one active session on 2026-12-15.
3. **Documents** — markdown, CSV and JSON files across finance, meetings, projects, study, journal, reviews, data and research.

## Query families (30 planned)
- Aggregation and ranking: monthly spend, top categories, largest expenses, method mix, tag totals.
- Temporal: weekday patterns, month boundaries, Dec 25/31, MoM changes, active timer on Dec 15.
- Exclusion and edge cases: soft-deleted duplicates, restored transaction, null fields, uncategorized rows.
- Cross-source: budget vs actual from JSON/CSV vs SQLite, reimbursement tracker vs tagged transactions, subscription audit vs actual charges.
- Documents: action item owners/status, contradictions, repeated topics, document counts and references.

## Evaluation metrics
- Answer correctness and numeric fidelity.
- SQL correctness (read-only, active-only where appropriate, UTC boundaries).
- Document citation accuracy and contradiction detection.
- Tool efficiency and latency; see research/benchmark-query-metrics.md.

## Actions
- A-107 freeze dataset and query families (done 2026-12-10).
- A-114 archive run notes by 2027-01-05.
- Related notes: research/agent-tooling-notes.md, study/notes-sql-window-functions.md.
