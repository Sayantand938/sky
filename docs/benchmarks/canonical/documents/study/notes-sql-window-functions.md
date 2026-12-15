# Study Notes — SQL Window Functions and SQLite JSON
Date: 2026-12-12
Topic: Window functions, CTEs, JSON arrays, date bucketing

## Window function patterns
- Running total: SUM(amount_minor) OVER (PARTITION BY category ORDER BY occurred_at ROWS UNBOUNDED PRECEDING).
- Ranking within month: ROW_NUMBER() OVER (PARTITION BY substr(occurred_at,1,7) ORDER BY amount_minor DESC).
- Month-over-month comparison: aggregate by month in a CTE, then use LAG(total) OVER (ORDER BY month).

## SQLite JSON patterns
- tags is stored as a JSON array string, e.g. ["work","reimbursable"].
- Expand tags with json_each(tags):
  SELECT json_each.value AS tag, SUM(t.amount_minor) FROM transactions t, json_each(t.tags) WHERE t.deleted_at IS NULL GROUP BY 1;
- Do not use LIKE '%tag%' for exact tag matches; substring matches can double-count work and work-lunch.

## Schema hygiene
- Use active_transactions for user-facing spend; it already filters deleted_at IS NULL.
- For audit questions, query transactions and include deleted_at.
- Timestamps are ISO-8601 UTC strings; substr(occurred_at,1,7) yields YYYY-MM.
- amount_minor is integer paise; divide by 100.0 for rupees in display, but keep integer arithmetic for totals.

## Pitfalls from our data
- November and December each contain soft-deleted duplicates and one restored active course transaction tagged restored.
- Two active rows have category = NULL; use COALESCE(category,'(uncategorized)') if reporting a complete breakdown.
- The action item register can disagree with meeting notes; always cross-check document dates.
