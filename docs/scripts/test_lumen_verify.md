# test_lumen_verify.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [What each case pins](#what-each-case-pins)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/lumen/tests/test_lumen_verify.sh` (a test, not a tool).

## Overview

Hermetic test of `lumen_verify.sh` using a STUB `lumen` binary, so no real index, no embedder and no network are
involved. It pins the verifier's five behaviours that matter: a gold file inside the top-k passes, a gold file
below k fails, an empty or erroring search is an ERROR (not "absent" and not a FAIL), an `unsupported` query
passes only when its gold is genuinely absent from what lumen can index, and the whole run is deterministic. The
`t9`-`t14` cases cover the recall threshold and the known-misses baseline ratchet.

## Prerequisites

- `bash`, `python3`, `mktemp`, `cmp`, `grep`.
- No `lumen`, no embedder, no network: the stub is written into the workspace and passed via `--lumen`.

## Usage examples

```sh
bash scripts/lumen/tests/test_lumen_verify.sh
```

No arguments, no flags. The stub answers by matching the LAST argument (the query word): `*alpha*` emits
`a.c b.c c.c`, `*beta*` emits `x1 … target.py` (rank 6), `*empty*` emits nothing, `*boom*` exits 3.

Measured on this host:

```text
PASS t1_top_k_hit
PASS t2_rank6_fails_at_k5
PASS t3_empty_is_error_not_absence
PASS t4_tool_error_is_error
PASS t5_unsupported_absent_passes
PASS t6_unsupported_present_fails
PASS t7_deterministic_and_scope_skip
PASS t8_k_is_honoured
PASS t9_recall_below_threshold_fails
PASS t10_known_miss_tolerated
PASS t11_new_miss_fails
PASS t12_fixed_known_miss_tightens_baseline
PASS t13_read_only_mode_reports_tighten
PASS t14_default_threshold_0_85
→ exit 0
```

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | all 14 cases passed |
| 1 | at least one case failed (the failing `FAIL tN_...` line names it) |

## What each case pins

| Case | Assertion |
| --- | --- |
| t1 | gold at rank 3 with `--k 5` → exit 0 |
| t2 | gold at rank 6 with `--k 5` → exit 1 |
| t3 | empty result set → exit 2 (an empty search is "could not look", never "absent") |
| t4 | stub exits 3 → exit 2 |
| t5 | `unsupported` query whose gold is not found → exit 0 |
| t6 | `unsupported` query whose gold IS found → exit 1 |
| t7 | two runs produce byte-identical `results.tsv`, and an entry with `in_tierA:false` is `SKIP` |
| t8 | `--k 1` with the gold at rank 2 → exit 1 (k is honoured, not ignored) |
| t9 | recall below `--min-recall` → exit 1 |
| t10 | a FAIL listed in the baseline is tolerated when recall meets the threshold → exit 0 |
| t11 | a FAIL not listed in the baseline is a `NEW_MISS` → exit 1 |
| t12 | a known miss that now passes is REMOVED from the baseline file (the ratchet only tightens) |
| t13 | `--no-update-baseline` reports `TIGHTEN` but leaves the file byte-identical |
| t14 | the default `--min-recall` is 0.85 |

## Edge cases — what a reader gets wrong

- **This suite proves the VERIFIER, not Lumen.** A green run says nothing about retrieval quality on a real index.
- **The stub's result order is fixed by the query word**, so a verifier change that re-sorts results differently
  shows up as a rank mismatch — that is intended.
- **t12/t13 rewrite or preserve a baseline file inside the workspace**; there is no live baseline involved.
- **The suite does not use `fake_ollama.py`** — it never indexes anything, which is why it is fast and why it
  cannot catch an embedder or index-format problem.
- **`--out` is always given** (`$T/o`), so the verifier's default `mktemp -d` cleanup behaviour is not exercised
  here.

## Side effects

One `mktemp -d` workspace holding the stub binary, the golden files, the baseline and the output directory;
removed in an `EXIT` trap. No network, no index.

## Internal behaviour

Write the stub `lumen` (a bash script emitting `<result:file filename="…">` lines with descending scores) →
helper `mk` writes a golden JSON list, `run` invokes the verifier with `--k 5 --out $T/o` → each case compares the
exit code (and, for t7/t12/t13, the produced files) → `exit $fail`.

## Related scripts

| File | Relation |
| --- | --- |
| [lumen_verify](lumen_verify.md) | The verifier under test |
| [test_gen_lumenignore](test_gen_lumenignore.md) | The sibling suite that uses the REAL lumen walker plus a stub embedder |
| [fake_ollama](fake_ollama.md) | The stub embedder the other suite uses; not used here |
| [gen_lumenignore](gen_lumenignore.md) | Scoping for the index a real verification would search |

## Last verified

2026-12-04 (executed on this host — the 14-line PASS block above is the real output, exit 0).
