# cm_anchor_seam_coverage.sh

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

Gate `CM-ANCHOR-SEAM-COVERAGE` — the ANCHOR layer of the §11.4.227(A) custody
regime. It asserts that every anchor in `scripts/gates/anchor_seam_coverage.tsv`
resolves to a seam that really exists.

## Overview

§11.4.227(A) binds every `CM-*` TOKEN that is NAMED in the governance corpus to be
either implemented in an executable gate site or registered as a deferral. An
anchor that names **no gate token at all** is invisible to that ledger: the corpus
then carries a rule with no seam and nothing counts it. The v74 P2 audit measured
19 such anchors (`docs/mission/v74/P2_anchor_enforcement_gap.md`, class
`SILENT-DEBT`) and the v74 P4 pass decided each one
(`docs/mission/v74/P4_silent_debt_anchors.md`).

This gate makes those decisions mechanical instead of prose. It reads the map and
refuses a row whose seam does not resolve, in exactly the way a missing
implementation is refused at the token layer.

## Prerequisites

* `bash` 4+, `git` (index reads only), `grep`, `sed`, `awk`.
* The map `scripts/gates/anchor_seam_coverage.tsv`, the canonical
  `Constitution.md`, the deferral registry
  `scripts/gates/gate_ledger_deferrals.tsv`, and the tracked-item registry
  `docs/owed_gate_implementations.md`.

## Usage examples

```bash
# the live verdict over this repository
bash scripts/gates/cm_anchor_seam_coverage.sh

# certify the instruments alone (the five needle pairs)
bash scripts/gates/cm_anchor_seam_coverage.sh --selftest

# point at a candidate map before committing it
bash scripts/gates/cm_anchor_seam_coverage.sh --map /tmp/draft_map.tsv
```

Exit codes: `0` every row resolved and every needle certified, `1` at least one
row FAILed (the verdict line names it), `2` BLIND (an input is unreadable, the
map parsed to zero rows, or a needle did not certify — never a pass), `64` usage.

## Invariants

| id | assert |
| --- | --- |
| ASC-A1 | the row's anchor is present as **exactly one** block-start heading in the canonical file (§11.4.227(B)(i)); 0 = absent, >1 = duplicated, both FAIL |
| ASC-A2 | the verdict is in the closed set `{a,b,c}` and no anchor appears twice |
| ASC-A3 | class (a): the cited seam RESOLVES — an implemented, tracked, non-mutation gate site carrying the token, OR a token already in the deferral registry, OR a tracked path |
| ASC-A4 | class (b): the token's conventional gate file exists, is tracked, carries the token literally, **and** is paired with its §1.1 mutation test |
| ASC-A5 | class (c): the cited `OWED-GATE-NNN` is present both in the registry's id column and in `docs/owed_gate_implementations.md` |
| ASC-A6 | five control needles certify the instruments before any verdict is issued |

## Edge cases

* **A carrier is not an implementation.** A token that appears in a test file, a
  `*_mutation_test.sh`, or in *this gate's own explanatory prose* is a CARRIER
  (§11.4.201(7)(a)). Both were measured on 2026-12-05: `CM-CODEGRAPH-SINGLE-WRITER`
  first resolved to `scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh`,
  then to this file's own comment, and the needles — not inspection — caught it.
* **An untracked file is not an implementation site.** A gate file present only in
  a working tree is absent from a fresh clone; counting it would inflate coverage
  on state nobody else can reproduce.
* **`--gates-dir` outside the repository is a test seam.** Tracked-ness is then
  reported `waived-fixture` in the summary line, so a fixture run can never be
  mistaken for a real-tree verdict.
* **An empty map is BLIND**, never clean (§11.4.201(6)).
* **`tests/gates/` is a legitimate pairing location** for a class (b) row, because
  this repository keeps some §1.1 siblings there; refusing those would be a
  false-positive refusal (§11.4.201(1)).

## Internal behaviour

1. Parse flags; resolve defaults from the script's own location (no hardcoded
   project path — §11.4.177/§11.4.28 keep the engine consumer-inherited).
2. Refuse (BLIND, exit 2) when any input is unreadable.
3. Run the five needle pairs through their real instruments.
4. Evaluate each row in order, emitting one `ANCHOR-SEAM-VERDICT:` line per row.
5. Emit `ANCHOR-SEAM-SUMMARY:` with the counts and the tracking mode.

## Related scripts

* `scripts/gates/cm_anchor_seam_coverage_mutation_test.sh` — the paired §1.1
  mutation test (15 cases).
* `scripts/gates/gate_ledger.sh` — the NAMED-gate layer of §11.4.227(A); this
  gate is its anchor-layer sibling and deliberately reuses its vocabulary.
* `scripts/gates/cm_qa_evidence_present_nonempty.sh` — the other gate landed by
  the same pass (§11.4.83).

## Last verified

2026-12-05 — `ANCHOR-SEAM-SUMMARY: rows=19 a=8 b=1 c=10 fail=0 blind=0
tracking=enforced pairing_waived=0 verdict=PASS`, with
`cm_anchor_seam_coverage_mutation_test.sh` reporting
`cases=15 mismatched=0 verdict=PASS`.
