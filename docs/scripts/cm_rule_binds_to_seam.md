# cm_rule_binds_to_seam.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:58:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **FR-010 / FR-011 / FR-018**: every *newly declared* enforcement rule resolves to a named seam that can
refuse, and a restatement of an already-bound `(seam, gate)` pair is refused with the covering rule named.

Anchor: **§11.4.227(A)** — a prose carrier never counts as an implementation. The gate refuses the **declaring
change** (the moment a rule is added) rather than auditing the debt afterwards, because an after-the-fact audit is
what produced the measured corpus deficit in the first place.

Three checks, in the order they can refuse:
1. **FR-011** — a rule anchor **newly added** by the change under test that resolves to no row in the bindings
   registry REFUSES the change. This is the load-bearing check: exact, and it fires on the first offender.
2. **FR-018** — a newly added anchor whose registry row duplicates the normalised `(seam-id, gate-token)` pair of
   an already-declared anchor REFUSES as a restatement, **naming the covering rule**. Keyed on the pair, never a
   bare subject substring (a substring key manufactures collisions between unrelated rules sharing a word).
3. **FR-010** — the measured no-seam count must not exceed the recorded baseline integer. Aggregate backstop only;
   see the slack caveat under Edge cases.

## Prerequisites
- POSIX `sh`, `grep`, `awk`, `sort`, `comm`, `sed`.
- `--corpus` — the governance corpus whose anchors are the rule population (default
  `constitution/Constitution.md` under `--root`).
- `--bindings` — the registry (default `<gates-dir>/rule_seam_bindings.tsv`).
- `--gates-dir` — directory of executable gate sites (default: this script's own directory).
- `--baseline` — the recorded no-seam ceiling, a **bare integer**, read-only (default
  `<gates-dir>/gate_ledger_baseline.txt`).
- Optional `--base` — the git ref the change under test is measured against (default `HEAD`, so uncommitted and
  staged new anchors are the "change under test" at the commit seam). `--base` is the only git-dependent input;
  without git the newly-added-anchor checks have nothing to compare and are silent about absent work.
- Environment variable `CONSUMER_ROOT` may supply the default root (`--root` overrides it).

## Usage examples
```bash
# the release-gating check from the repository that holds Constitution.md
sh scripts/gates/cm_rule_binds_to_seam.sh --root . --corpus Constitution.md

# a consumer project whose corpus lives in the submodule
sh scripts/gates/cm_rule_binds_to_seam.sh --root /path/to/project

# measure against an explicit base instead of HEAD
sh scripts/gates/cm_rule_binds_to_seam.sh --root . --corpus Constitution.md --base origin/main

# self-validation of the instrument
sh scripts/gates/cm_rule_binds_to_seam.sh --selftest
```
**There is no `--quiet` flag and no `-h`.** An unknown argument exits `2`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — no newly added unbound anchor, no new restatement, and the measured count is within the baseline. |
| `1` | FAIL — at least one FR-011/FR-018/FR-010 finding. Prints `CM-RULE-BINDS-TO-SEAM: FAIL — <n> finding(s)`. |
| `2` | REFUSE / BLIND — an input cannot be read (corpus, bindings, baseline), or a bad argument. |

## Edge cases
- **Default corpus path resolution.** With no `--root`/`--corpus`, the default is derived from the script's own
  location. In an isolated git worktree this resolves to the *parent* directory, so the measured run was
  `REFUSE: store_UNREADABLE — corpus not readable: /home/milosvasic/.cache/claude-tmp/constitution/Constitution.md`
  (exit `2`). Pass `--root . --corpus Constitution.md` when running from a checkout root.
- **A shared baseline with measured slack (read this before "fixing" anything).** The `--baseline` file is
  **shared** with the §11.4.227(A) gate-token ledger, whose integer counts *unimplemented gate tokens*. This gate
  measures a **different population** — rule anchors with no binding row. On 2026-12-04 that file contains `0`
  while the measured no-seam rule count was **253**, so the FR-010 check FAILs unconditionally in this checkout:
```text
  FAIL: FR-010 ratchet violated — measured no-seam rule count 253 EXCEEDS the recorded baseline 0
  CM-RULE-BINDS-TO-SEAM: FAIL — 1 finding(s)
```
  The header documents the shared-baseline problem and states the baseline counted 420 at authoring time; the file
  now reads `0`. **Per-population baseline calibration is owed work** (§11.4.197): FR-011, which fires on the first
  unbound rule, is the real refusal. This gate NEVER writes the baseline — `gate_ledger.sh` parses it as a bare
  integer and any annotation added here would break that consumer.
- **Pre-existing duplicate pairs are REPORTED, never refused.** Refusing them would retro-refuse a corpus this gate
  did not author — a false-positive refusal, which §11.4.201(1) rates as serious as a false pass. Only **newly
  added** anchors can trigger FR-018.
- **Silence about absent work is correct**: with no new anchors against `--base`, the FR-011/FR-018 checks report
  `OK ... nothing to bind`.
- **Honest boundaries (§11.4.6), quoted from the header rather than paraphrased:**
  1. The baseline ratchet has measured slack and cannot fire on a single new unbound rule (see above).
  2. "Resolves to an executable gate site" is a **reachability** claim, not an execution claim — it does not prove
     the file is reached on every run, nor that it has ever refused anything.
  3. Pair-collision is the **decidable projection** of restatement. Two rules that mean the same thing while
     binding different pairs are NOT caught and are not claimed to be; semantic overlap stays §11.4.142 /
     §11.4.194 review territory.

## Internal behaviour
1. Resolves `ROOT` (`--root` → `$CONSUMER_ROOT` → inferred from the script location), then the corpus, bindings,
   gates dir and baseline; an unreadable input is `REFUSE` (exit `2`).
2. Reads the baseline as a bare integer without writing it.
3. Enumerates rule anchors in the corpus and the `(seam-id, gate-token)` rows in the bindings registry.
4. Computes the set of anchors **newly added** between `--base` and the working tree; each must have a registry row
   (FR-011) and must not duplicate an existing pair (FR-018), naming the covering rule when it does.
5. Counts every anchor with no binding row and compares it with the baseline (FR-010).
6. Prints the findings, then `CM-RULE-BINDS-TO-SEAM: FAIL — <n> finding(s)` or the PASS line.

## Paired mutation
`scripts/gates/cm_rule_binds_to_seam_mutation_test.sh` is the §1.1 paired mutation and the file the release suite
invokes. It adds a corpus anchor with no registry row and a duplicate `(seam, gate)` pair in a scratch tree and
requires FR-011 and FR-018 to refuse, and it exercises the readable-input refusals — the proof that the checks are
not presence-only.

## Related scripts
- `scripts/gates/rule_seam_bindings.tsv` — the `(anchor, seam-id, gate-token)` registry.
- `scripts/gates/gate_ledger_baseline.txt` — the shared bare-integer ceiling (read-only here).
- `scripts/gates/gate_ledger.sh` — the sibling consumer of that same file; do not annotate it.
- `scripts/gates/cm_gate_ledger_ratchet.sh` — the gate-token ledger this gate's backstop is coupled to.
- `scripts/gates/cm_unreferenced_gate_bound_or_retired.sh` — the gate-file analogue of this sweep.
- `Constitution.md` §11.4.227, §11.4.201, §11.4.28 — the anchors.

## Last verified
2026-12-04T18:58:10Z — `sh scripts/gates/cm_rule_binds_to_seam.sh --root . --corpus Constitution.md` → exit `1`,
with the FR-010 shared-baseline slack documented above as the sole finding:

```text
OK   FR-011/FR-018: no anchor newly added against HEAD — nothing to bind, and silence about absent work is correct
FAIL: FR-010 ratchet violated — measured no-seam rule count 253 EXCEEDS the recorded baseline 0 ...
CM-RULE-BINDS-TO-SEAM: FAIL — 1 finding(s)
```

The zero-argument form was also run and is BLIND (exit `2`) in a worktree, as recorded under Edge cases.
