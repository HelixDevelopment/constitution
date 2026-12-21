# README badge row — owed follow-ups from review round 1 (2026-12-21)

**Revision:** 1
**Last modified:** 2026-12-21T01:25:00Z

Placeholders for findings of the independent review of `task/main-readme-badges`, each with no tracker row yet
(ids are PENDING until the allocator assigns real ones; each is a separate item, none fixed here).

| Placeholder | Finding | What is owed |
| --- | --- | --- |
| CON-PENDING-MAIN-README-BADGES-F3 | The Version badge reads `v74-pre-2` although `main` is far past that tag, and the release regex does not match `-pre-N` headings (a PROVISIONAL heading is classed `unreleased`). Colour is amber either way. | Fix the CHANGELOG-head reading in `scripts/badges/compute_badges.sh` and add a RED test. |
| CON-PENDING-MAIN-README-BADGES-F4 | The row depends on gate and mutation counts, so any PR adding a `cm_*.sh` changes the computed row: other PRs' merge candidates fail `badges`, and two PRs recomputing line 3 conflict. | Operator design decision: compute the row at landing time, or make count-only drift a separate non-blocking verdict. |
| CON-PENDING-MAIN-README-BADGES-F5 | The Twins badge counts the seven tracked `.docx` files as stale twins, but `export_docs_formats.sh` never produces `.docx`, so Twins stays red and Readiness `blocked`. | Either teach the exporter `.docx` or retire the `.docx` files by an operator decision (§11.4.122). |
| CON-PENDING-MAIN-README-BADGES-GAP | The row has no open-defects badge and no production-readiness gauge, both in the §11.4.259 minimum class floor. | Add both badges to the computer with golden fixtures. |
