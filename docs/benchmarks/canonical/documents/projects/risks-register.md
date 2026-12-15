# Risks Register
Last reviewed: 2026-12-15
Owner: Meera Iyer

| Risk ID | Risk | Owner | Likelihood | Impact | Status | Mitigation |
| --- | --- | --- | --- | --- | --- | --- |
| R-01 | OAuth token refresh blocks Atlas beta | Arjun Nair | High | High | Open | Pairing session 2026-12-16; fallback token cache rotation |
| R-02 | Benchmark data drift breaks comparisons | Kabir Rao | Medium | Medium | Mitigated | Deterministic seed script and fixed IDs; verify schema version 4 |
| R-03 | Subscription creep and unverified cancellations | Ritu Sen | Medium | Low | Open | Monthly subscription audit; action A-112 |
| R-04 | Study plan collides with Atlas crunch | Ananya Rao | Medium | Medium | Watch | Protect morning study blocks; review weekly |
| R-05 | Finance notes disagree with ledger | Ritu Sen | Low | Medium | Open | Use active transactions as source of truth; reconcile monthly |
| R-06 | Client asks for out-of-scope CSV export | Meera Iyer | Medium | Medium | Watch | Logged as backlog item A-109 |

## Review notes
- R-01 escalated from Medium to High on 2026-12-14 after staging refresh failures.
- R-02 mitigation landed with the canonical seed under /tmp/sky-bench/canonical/.
- R-05 evidence: retro says A-104 is done while the action register says In Progress; November study log also has an untracked row.
