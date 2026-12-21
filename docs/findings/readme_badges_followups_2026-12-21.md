# README badge row — owed follow-ups from review round 1 (2026-12-21)

**Revision:** 2
**Last modified:** 2026-12-21T09:05:00Z

Placeholders for findings of the independent review of `task/main-readme-badges`, each with no tracker row yet
(ids are PENDING until the allocator assigns real ones; each is a separate item, none fixed here).

| Placeholder | Finding | What is owed |
| --- | --- | --- |
| CON-PENDING-MAIN-README-BADGES-F3 | The Version badge reads `v74-pre-2` although `main` is far past that tag, and the release regex does not match `-pre-N` headings (a PROVISIONAL heading is classed `unreleased`). Colour is amber either way. | Fix the CHANGELOG-head reading in `scripts/badges/compute_badges.sh` and add a RED test. |
| CON-PENDING-MAIN-README-BADGES-F4 | The row depends on gate and mutation counts, so any PR adding a `cm_*.sh` changes the computed row: other PRs' merge candidates fail `badges`, and two PRs recomputing line 3 conflict. | Operator design decision: compute the row at landing time, or make count-only drift a separate non-blocking verdict. |
| CON-PENDING-MAIN-README-BADGES-F5 | The Twins badge reads 1/7 because six root documents (`Constitution`, `CLAUDE`, `AGENTS`, `QWEN`, `GEMINI`, `CHANGELOG`) have their tracked `.html`/`.pdf` older, by commit time, than their Markdown. (The first version of this row blamed seven tracked `.docx` files; that was wrong: no root `.docx` exists. Corrected in round 3, review r2 N4.) | Regenerate those six twins, or decide by an operator decision that they are not maintained. |
| CON-PENDING-MAIN-README-BADGES-GAP | The row has no open-defects badge and no production-readiness gauge, both in the §11.4.259 minimum class floor. | Add both badges to the computer with golden fixtures. |
| CON-PENDING-MAIN-README-BADGES-N2 | The gate counter counted test drivers (`cm_*_oracle_test.sh`, `cm_*_reviewer_mutants_test.sh`) as unpaired gates, publishing a false amber `357/359`. FIXED in this branch (round 3): a `cm_<gate>_<suffix>_test.sh` whose stem extends an existing gate is a driver, derived from the pairing convention; RED selftest case `drv`/`drvctl` added. | Follow-up only if a driver is ever named without its gate as a prefix (it would count as a gate again). |
| CON-PENDING-MAIN-README-BADGES-N3 | The Twins test is satisfied by touching `.html`/`.pdf` in the same commit as the Markdown without regenerating (review r2 probe): it proves "committed together", not "rendered from this Markdown". `CM-README-EXPORT-SYNC` is mtime-only too. | Add a content-identity check (the latest R-entry or the badge row present in the html and in the pdf text) with a golden-bad fixture. |
