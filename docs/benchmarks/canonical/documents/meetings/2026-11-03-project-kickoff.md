# Atlas Onboarding — Project Kickoff
Date: 2026-11-03
Time: 10:00–10:50 IST
Attendees: Ananya Rao, Meera Iyer, Arjun Nair, Priya Shah, Kabir Rao
Absent: Ritu Sen

## Context
Atlas is the analytics onboarding migration for Nimbus Labs. We will move the event ingestion pipeline to the new schema and ship a dashboard export before the client's Q1 planning cycle.

## Decisions
- Use SQLite for local benchmark fixtures and PostgreSQL for Atlas staging (see projects/decision-log.md, D-001).
- Keep auth token refresh in Arjun's workstream; no external identity provider migration this quarter.
- Weekly Atlas sync every Tuesday; monthly retro on the last Tuesday.
- Internal beta target: **2027-01-15**. Public launch target: **2027-02-01**.

## Action items
- A-101 — Map existing event schema and migration risks (owner Kabir Rao, due 2026-11-10).
- A-102 — Implement OAuth token refresh and auth middleware (owner Arjun Nair, due 2026-11-20).
- A-103 — Define QA fixtures and migration checks (owner Kabir Rao, due 2026-11-24).
- A-104 — Reconcile November budget and subscriptions (owner Ritu Sen, due 2026-11-28).
- A-105 — Finalize dashboard export API shape (owner Ananya Rao, due 2026-12-04).

## Notes
Priya will share dashboard wireframes by Friday. Meera owns client communication. See projects/team-roster.md and projects/atlas-roadmap.md.
