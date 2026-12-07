# Measured route comparison — CodeGraph vs Lumen vs grep+read

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T02:40:00Z |
| Status | active |

## Table of contents

- [Per-question](#per-question)
- [Aggregates (from `summary.txt`)](#aggregates-from-summarytxt)
- [Reading the table honestly](#reading-the-table-honestly)
- [Consequence for the policy](#consequence-for-the-policy)
- [Evidence packaging](#evidence-packaging)

Host: load average ≈ 29 (64 CPUs, other projects' embedding servers resident). Repo: this
constitution checkout at `c648427f`. Determinism: **IDENTICAL over n=3 repeats**
(canonical `880f6bde71739b6b`, `repo/canonical.sha256`).

Question set: `golden_questions.json` — 7 questions (4 structural, 3 semantic); **2 of the 7 target
`.sh` files**, deliberately, because neither index covers shell.

## Per-question

| Q | class | question target | grep+read | CodeGraph | Lumen |
| --- | --- | --- | --- | --- | --- |
| M1 | py | semantic | HIT 1437kB 359257tok | MISS 7kB 1953tok | BLOCKED 0kB 0tok |
| M2 | sh | semantic | HIT 78kB 19517tok | EMPTY 0kB 1tok | BLOCKED 0kB 0tok |
| M3 | py | semantic | HIT 109kB 27268tok | HIT 1kB 300tok | BLOCKED 0kB 0tok |
| S1 | py | structural | HIT 113kB 28268tok | HIT 1kB 315tok | BLOCKED 0kB 0tok |
| S2 | py | structural | HIT 155kB 38753tok | HIT 8kB 2238tok | BLOCKED 0kB 0tok |
| S3 | sh | structural | HIT 241kB 60358tok | MISS 5kB 1496tok | BLOCKED 0kB 0tok |
| S4 | py | structural | HIT 164kB 41077tok | HIT 3kB 834tok | BLOCKED 0kB 0tok |

## Aggregates (from `summary.txt`)

```text
determinism: IDENTICAL (n=3, canonical=880f6bde71739b6b)
grep       questions=7 calls=14 bytes=2297990 est_tokens=574497 hit=7 miss=0 empty=0 error=0 blocked=0
codegraph  questions=7 calls=7 bytes=28545 est_tokens=7136 hit=4 miss=2 empty=1 error=0 blocked=0
lumen      questions=7 calls=7 bytes=0 est_tokens=0 hit=0 miss=0 empty=0 error=0 blocked=7
```

## Reading the table honestly

* **grep + read finds every answer and costs ~80× more context.** 2.30 MB total (≈574 k est. tokens)
  versus CodeGraph's 28.5 kB (≈7.1 k) — and it takes 2 calls per question (search + read) versus 1.
  On a repository with 2 MB rendered `.html` twins, a generic pattern matches a governance render and
  an agent that then reads the top hit buys a six-figure token bill for a one-line answer. That is the
  concrete cost the tiered policy exists to avoid.
* **CodeGraph answers 4/7** — a single call each, ~4 kB per answer. Its three failures are informative
  rather than mysterious: S3 and M2 target `.sh` files (the index holds zero of this repo's 1 670
  tracked `.sh`), and M1 ("index proven complete before ready") is an *intent* question, which is
  Tier 2's job, not Tier 1's. So CodeGraph is precise where it applies and structurally blind outside
  `.py/.go/.json/.yaml/.ts/.js`.
* **Lumen produced no measurement on this host**: every probe hit the per-query budget (8 s here,
  25 s in a separate run — both insufficient). The route is not "absent": a 1-file index answers
  correctly in 14.5 s (`gen_lumenignore.py`, score 0.82), so the mechanics work; the embedding
  backend is the bottleneck (one cold request took 84 s, warm 20–30 s, at this load). Recorded as
  `BLOCKED` with the reason, never as a miss (§11.4.273).
* **The measurement itself needed three fixes before it was trustworthy**, each found by a
  divergence rather than assumed: `rg` must run `-j 1 --sort path` (parallel traversal changes which
  file is "top-ranked"), the read leg must be capped (otherwise one accidental documentation hit
  dominates the aggregate), and the instrument must **exclude its own output directory** — the bench
  writes into the project it measures, and on repeat 2 it was matching the results it had just
  written (1.43 MB → 1.52 MB → 1.60 MB), i.e. classic observer contamination (§11.4.201(10)).

## Consequence for the policy

Tier 1 for structural questions over indexed languages; Tier 2 for intent (slow path on a loaded
host, and it must say so rather than silently degrading); **Tier 3 is the correct route for shell**,
not a fallback. The policy document states all three.

## Evidence packaging

`repo/raw/<id>.<route>.out` holds every route output verbatim up to 32 KiB. A larger output is
committed as `<id>.<route>.out.sha256` (identity + exact byte count) plus a 4 KiB `.head` — the grep
route's answers are intentionally large outputs (that IS the finding), and committing megabytes of
matched lines would be exactly the §11.4.30 artifact bloat the constitution forbids. Regenerate any
full output with the command in `README.md` §6.
