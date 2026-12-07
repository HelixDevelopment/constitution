# cm_qa_evidence_present_nonempty.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:46:02Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Invariants](#invariants)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Gate `CM-QA-EVIDENCE-PRESENT-NONEMPTY` — the decidable core of §11.4.83.

## Overview

§11.4.83 requires every shipped feature to carry a recorded end-to-end transcript
plus its attachments under `docs/qa/<run-id>/`, one directory per feature run, and
states that "a feature with no QA transcript is itself a §107 PASS-bluff". The
release-time half of that mandate needs the feature→run mapping, which is consumer
DATA and is carried as owed work. This gate asserts the part that needs no mapping
and that had no seam at all: the tree exists, every run directory actually carries
evidence, and no directory was created as a hollow claim.

## Prerequisites

* `bash` 4+, `find`, `wc`.
* A QA evidence tree (`docs/qa` by default) in the project under test.

## Usage examples

```bash
# the live verdict over this repository
bash scripts/gates/cm_qa_evidence_present_nonempty.sh

# a fixture tree
bash scripts/gates/cm_qa_evidence_present_nonempty.sh --dir /tmp/qa-fixture

# a project that ships no user-visible feature yet DECLARES the absence
bash scripts/gates/cm_qa_evidence_present_nonempty.sh --allow-absent
```

Exit codes: `0` every run directory carries non-zero evidence, `1` at least one
violation, `2` BLIND (unreadable tree, zero run directories, or an uncertified
needle — never a pass), `3` SKIP (absence DECLARED with `--allow-absent`; never a
pass and never silently green), `64` usage.

## Invariants

| id | assert |
| --- | --- |
| QE-1 | the declared tree exists and is a directory (§11.4.83(1) "no exception, no escape hatch"); absent → FAIL unless the absence is DECLARED, which is reported SKIP |
| QE-2 | at least one run directory exists; zero is BLIND, not clean (§11.4.201(6)) |
| QE-3 | every run directory holds at least one evidence file |
| QE-4 | no run directory is HOLLOW: all its files zero bytes → FAIL |
| QE-5 | every run-id is whitespace-free, i.e. greppable in a commit message or tracker row |
| QE-6 | the enumerator is control-needled: a file known to exist is seen, a fabricated name is not |

## Edge cases

* **A zero-byte file beside real evidence is legitimate.** Measured on this corpus
  2026-12-05, the naive "every file non-zero" rule produced **38 hits and every one
  was a meaningful zero** — an empty `excluded.jsonl` (nothing excluded), an empty
  `*.findings.txt` (no findings), an empty compare file (no diff). Failing those
  would be the §11.4.201(1) false-positive refusal, a FAIL-bluff of the same
  severity as the pass it would guard. Zero-byte companions are counted and
  reported (`zero_byte_companions=`) and never failed.
* **A tree with only root-level files has no feature run in it** → BLIND, not PASS.
* **Declared absence is SKIP, never PASS** — a project that later ships a feature
  loses the declaration, so the escape cannot silently become the norm.

## Internal behaviour

1. Resolve `--dir` (default `<root>/docs/qa`) and refuse to guess.
2. Certify the enumerator with the positive/negative needle pair.
3. Walk run directories; for each, count files and non-zero files.
4. Emit one `QA-EVIDENCE-VERDICT: FAIL …` line per violation and a
   `QA-EVIDENCE-SUMMARY:` line carrying the counts.

## Related scripts

* `scripts/gates/cm_qa_evidence_present_nonempty_mutation_test.sh` — paired §1.1
  mutation test (10 cases, including the zero-byte-companion false-positive guard).
* `scripts/testing/sync_issues_docs.sh` — the doc-sync seam that exports the
  project's document family (§11.4.22).

## Last verified

2026-12-05 — `QA-EVIDENCE-SUMMARY: run_dirs=102 files=7085 bytes=52531374
zero_byte_companions=38 fail=0 blind=0 verdict=PASS` on this repository's own
`docs/qa` tree.
