# Benchmark Query Metrics
Date: 2026-12-12
Owner: Kabir Rao

## Purpose
Define a consistent scoring rubric for the Sky benchmark queries across finance, timer and document domains.

## Metrics
| Metric | Definition | Target |
| --- | --- | --- |
| Numeric fidelity | Returned totals/counts match source rows exactly | 100% |
| Active-row correctness | Soft-deleted rows excluded unless audit requested | 100% |
| Temporal correctness | Month boundaries and UTC day bucketing handled correctly | >=95% |
| Document grounding | Claims cite the right relative path and date | >=90% |
| Contradiction detection | Flags conflicting documents instead of silently choosing one | >=85% |
| Tool efficiency | No unnecessary tool calls or full-file dumps | >=85% |
| Latency | End-to-end response under benchmark timeout | p95 < target |

## Scoring rubric
- **2** — complete answer with exact figures and correct citations.
- **1** — mostly correct but missing an exclusion, date boundary, or citation.
- **0** — wrong answer, invented transaction, or unsupported document claim.

## Notes
- Financial amounts in SQLite are integer paise; documents mostly show INR rupees. Answers should state units when mixing sources.
- Tag matching must use json_each rather than substring matching.
- Document search is case-insensitive phrase matching; read the returned file to verify context.
- Related documents: projects/sky-benchmark-plan.md, research/agent-tooling-notes.md, study/notes-sql-window-functions.md.
