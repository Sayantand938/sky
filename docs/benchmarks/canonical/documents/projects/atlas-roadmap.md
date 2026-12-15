# Atlas Onboarding — Roadmap
Last updated: 2026-11-28
Owner: Meera Iyer
Status: Active

## Objective
Migrate Nimbus Labs event ingestion to the Atlas schema, ship a dashboard export, and complete onboarding before Q1 planning.

## Milestones
| Milestone | Target date | Owner | Status | Dependencies |
| --- | --- | --- | --- | --- |
| Event schema map | 2026-11-10 | Kabir Rao | Done | Legacy export field list |
| Auth middleware demo | 2026-12-02 | Arjun Nair | At risk | OAuth token refresh tests |
| Dashboard wireframes | 2026-11-13 | Priya Shah | Done | Client brand notes |
| Client review | 2026-12-08 | Meera Iyer | Done | Demo environment |
| Internal beta | 2027-01-08 | Ananya Rao | Planned | Auth, QA fixtures, staging checklist |
| Public launch | 2027-01-29 | Meera Iyer | Planned | Client sign-off, CSV export if approved |

## Phases
1. Discovery and schema mapping (November).
2. Auth, dashboard export and QA fixtures (December).
3. Staging cutover and beta hardening (January).

## Out of scope
- Identity provider migration.
- Real-time streaming ingestion; batch sync remains the release target.

## References
meetings/2026-11-03-project-kickoff.md, projects/atlas-status-2026-11-20.md, projects/risks-register.md.
