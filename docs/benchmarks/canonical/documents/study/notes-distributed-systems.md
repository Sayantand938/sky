# Study Notes — Distributed Systems
Date: 2026-11-22
Topic: Replication, quorum and partitioning
Source: DDIA chapters 5–6, Raft paper

## Key ideas
1. **Replication lag** creates read-your-writes anomalies unless reads are routed to the leader or tracked with a write token.
2. **Quorum writes** (W + R > N) improve consistency but do not guarantee linearizability by themselves.
3. **Partitioning** by key range helps range scans; hash partitioning spreads hot keys. Rebalancing must avoid moving all data at once.
4. **Idempotency keys** make retried writes safe during failover; this is directly relevant to Atlas webhook retries.
5. **Leader leases** simplify stale-leader detection but depend on bounded clock drift.

## Atlas connection
- The webhook retry bug on 2026-11-07 was caused by missing idempotency on duplicate delivery.
- Auth token refresh is a separate failure mode from replication; do not conflate session rotation with data consistency.

## Open questions
- When should a read repair be synchronous versus background?
- How do quorum reads interact with read replicas in staging?

## Related documents
notes/reading-list.md, study/notes-sql-window-functions.md, meetings/2026-11-17-infra-review.md.
