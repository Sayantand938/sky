# Decision Log
Owner: Meera Iyer

| ID | Date | Decision | Context | Owner | Status |
| --- | --- | --- | --- | --- | --- |
| D-001 | 2026-11-05 | Use SQLite for local benchmark fixtures and PostgreSQL for Atlas staging | Local reproducibility and fast tests; staging needs concurrent writers | Ananya Rao | Accepted |
| D-002 | 2026-11-17 | Database tool opens SQLite read-only and allows a single SELECT/WITH query | Prevent accidental mutation during analytics queries | Arjun Nair | Accepted |
| D-003 | 2026-11-17 | active_transactions view hides soft-deleted rows for reporting | Avoid duplicate charges in finance summaries | Ritu Sen | Accepted |
| D-004 | 2026-11-24 | Keep timer active-session invariant in application logic, not a DB unique index | Supports emergency recovery and explicit migration path | Ananya Rao | Accepted |
| D-005 | 2026-12-01 | Approve Figma Pro and cancel Netflix before December renewal | Subscription cleanup; Figma needed for dashboard polish | Ritu Sen | Accepted |
| D-006 | 2026-12-10 | Freeze canonical benchmark seed with deterministic IDs | Needed for reproducible benchmark comparisons | Ananya Rao | Accepted |
| D-007 | 2026-12-15 | Reaffirm read-only SQL tool and document search as separate tools | Different failure modes; keep routing transparent | Kabir Rao | Accepted |

## Notes
- D-005 depends on A-112; the December Netflix charge is a reconciliation exception.
- D-004 means a database check must confirm exactly one row has stopped_at IS NULL.
