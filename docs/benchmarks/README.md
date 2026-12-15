# Sky benchmark data and artifacts

This folder keeps the Nov–Dec 2026 benchmarking assets inside the repository so
they survive /tmp cleanup and machine changes.

- canonical/sky.db — deterministic seeded SQLite database
- canonical/documents/ — 40 seeded documents
- canonical/seed_manifest.md — checksum/seed facts
- seed.py — deterministic dataset generator
- queries/ — original finance/timer/documents query sets plus new, promax and
  ultra hard suites
- results/ — raw and independently graded JSON for the benchmark runs described
  in ../sky-benchmark-testing-notes.md

Run commands from server/:

~~~bash
dart run tool/bench.dart --queries ../docs/benchmarks/queries/ultra.json \
  --out /tmp/ultra-results.json \
  --db ../docs/benchmarks/canonical/sky.db \
  --docs ../docs/benchmarks/canonical/documents --domain ultra
dart run tool/grade.dart --in /tmp/ultra-results.json \
  --out /tmp/ultra-graded.json --concurrency 4
~~~

The grader defaults to deepseek-v4.1-flash and grades answers against each
query's checks/mustNot rubric. See ../sky-benchmark-testing-notes.md for results,
rubric caveats and failure analysis.
