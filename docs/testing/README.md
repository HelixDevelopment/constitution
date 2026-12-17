# Testing docs — index

Index of every Markdown document under `docs/testing/`. This file exists so that no document below is
an orphan: `README.md` links a directory, and a directory link resolves to its `README.md`
(§11.4.212 — no document may be unreachable from the README). Titles are each document's own
H1, read from the file itself; nothing here is invented.

Test-type coverage and testing methodology notes.

**4 documents.** (Counted 2026-12-09: every `.md` under `docs/testing/` except this index.)

- [tests/test_type_coverage.sh — user guide (§11.4.18)](test_type_coverage.md)
- [tests/bench/test_benchmarking_mutations.sh — the paired §1.1 mutation proof for the `benchmarking` type](test_benchmarking_mutations.md)
- [test_retrieval_benchmark.sh — the `benchmarking` test-type entry point](test_retrieval_benchmark.md)
- [test_ux.sh — the hermetic `ux` test-type entry point](test_ux.md)
