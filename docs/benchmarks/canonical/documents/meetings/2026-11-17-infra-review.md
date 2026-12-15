# Infrastructure and Tooling Review
Date: 2026-11-17
Attendees: Ananya Rao, Arjun Nair, Kabir Rao, Meera Iyer

## Topics
1. Read-only SQL guard for the database tool: allow SELECT/WITH only, reject writes at the parser and open SQLite in read-only mode.
2. Document tools: support md, txt, csv, json, yaml and pdf; cap file size at 2 MiB and require relative paths.
3. Backup and migration discipline: no manual edits to schema version; Drift must open database version 4 without migration.
4. Benchmark direction: use a canonical seeded dataset with deterministic IDs for finance, timer and document domains.

## Decisions
- Adopt a single active_transactions view for human-facing finance summaries; SQL authors may use transactions with deleted_at IS NULL when they need audit visibility.
- Keep the local benchmark dataset under /tmp/sky-bench/canonical/ and the seeding script at /tmp/sky-bench/seed.py.
- Log all tool risks in projects/risks-register.md (R-02 data drift, R-05 finance spreadsheet mismatch).

## Actions
- A-103 — Add SQL guard timeout and rejection tests (owner Arjun Nair, due 2026-11-24).
- A-107 — Draft benchmark plan and query families (owner Ananya Rao, due 2026-12-10).
