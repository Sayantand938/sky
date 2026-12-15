# Agent Tooling Notes — SQL vs Documents
Date: 2026-12-15
Author: Kabir Rao

## Observations
1. **SQL tool** is reliable for exact aggregates, filtering by date, category, method, person and tags. It enforces read-only access and a single SELECT/WITH statement.
2. **Document tool** is reliable for narrative context, action items, owners, contradictions and budgets. Search returns matching file paths and line numbers; read returns character slices.
3. **Routing**: start with schema/describe for SQL structure, use documents for policy or meeting context, then return to SQL to verify figures.
4. **Common failure modes**:
   - Forgetting deleted_at IS NULL when querying transactions.
   - Treating JSON tag strings as plain text.
   - Comparing December snapshot JSON (data/time-summary-2026-12.json, as of December 15) against full-month SQL totals.
   - Counting the untracked study-log row as timer time.
5. **Grounding**: when documents disagree, report both sources with dates rather than inventing a third answer.

## Test ideas
- Cross-check budget JSON against finance summary CSV and monthly reports.
- Find the transaction restored with the restored tag and explain why it stays active.
- Compare study minutes in November timer sessions with study/study-log-2026-11.csv.
- Identify the one active session on December 15 and its category.

## References
study/notes-sql-window-functions.md, research/benchmark-query-metrics.md, projects/sky-benchmark-plan.md.
