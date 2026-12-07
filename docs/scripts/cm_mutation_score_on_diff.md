# cm_mutation_score_on_diff.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:03:40Z |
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
Measures a **mutation score** — `killed / generated` — over the **changed lines of a supplied diff**, using the
POSIX-shell mutation engine `scripts/gates/lib/shell_mutation_engine.sh`, and compares it to a threshold read from
protected configuration.

This is mechanical mutation testing over a diff. It is explicitly **not** the guard-viability ratio of one authored
mutation per gate that §1.1 produces; the two are different metrics, and this gate exists so the stronger one can
eventually be *measured* rather than claimed (feature `002-anti-slop-enforcement`, task T408b, tracked as
`ATM-1023`, closing the owed-work half of `CT-4`).

Anchor context: §1.1 (every gate paired with a mutation), §11.4.224 (test-first discipline), §11.4.201(8) (a metric
must be validated against the definition of done — see the honest boundary).

## Prerequisites
- POSIX `sh`, `sed`, `awk`, `grep`, `mktemp`, `patch` or equivalent used by the engine.
- `--diff` — a unified diff whose **new-file** changed lines are scored. Paths inside the diff are resolved
  **relative to the current directory**, so run it from the repository root.
- `--threshold-file` — default `mutation_score_threshold.txt` beside this script.
- `--map` — default `mutation_score_kill_map.tsv` beside this script; maps changed file extensions/paths to the
  kill command that decides survival.
- `--workdir` — optional scratch dir for mutants (default: a `mktemp -d`, removed on exit).
- Source files are **never** edited; mutants are written only inside the workdir (§11.4.84).
- Parses clean under both `sh -n` and `bash -n`.

## Usage examples
```bash
# score the working-tree diff from the repository root
git diff > /tmp/wt.diff
sh scripts/gates/cm_mutation_score_on_diff.sh --diff /tmp/wt.diff

# terse, with an explicit threshold and map
sh scripts/gates/cm_mutation_score_on_diff.sh --diff /tmp/wt.diff \
  --threshold-file scripts/gates/mutation_score_threshold.txt \
  --map scripts/gates/mutation_score_kill_map.tsv --quiet

# keep the mutants for inspection
sh scripts/gates/cm_mutation_score_on_diff.sh --diff /tmp/wt.diff --workdir /tmp/mut-keep

# golden-TRUE / golden-FALSE / blind-control self-validation
sh scripts/gates/cm_mutation_score_on_diff.sh --selftest
```
`--quiet` suppresses per-file lines; verdicts always print. There is no `--help`/`-h` and no `--root`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS (score at or above threshold) **or** an honest SKIP (threshold unset, no changed shell file, or nothing mapped). |
| `1` | FAIL — score below threshold, or a measurement that cannot be trusted (`BASELINE_RED` / `KILLER_BLIND`). |
| `2` | Usage / unreadable input (missing diff, unreadable threshold or map). |

Note the SKIP is exit `0`: this gate distinguishes "nothing to score" from "scored and failed", but a SKIP is
**not** a PASS claim about the diff — read the verdict line, do not read the code alone.

## Edge cases
- **An untrustworthy measurement FAILs rather than SKIPs.** `BASELINE_RED` means the kill command already fails on
  the *unmutated* source, so every mutant would be "killed" and the score would be a free 100%. `KILLER_BLIND` means
  the sentinel mutant survived, so the kill command detects nothing and the score would be a meaningless 0%. Both
  directions fabricate a number, so both refuse. That is the whole point: the failure mode this gate exists to
  prevent is a score that reads well and measures nothing.
- **A mapped file that does not resolve** (wrong cwd) is reported `UNSCORED` and named, never silently skipped.
- **Threshold unset** → honest SKIP (exit `0`), because a threshold is consumer data (§11.4.35).
- **No changed shell file / nothing mapped** → honest SKIP (exit `0`), named in the verdict.
- **Equivalent mutants count as survivors**, which is why the score is relative to the engine's declared operator
  set — see the honest boundary.
- **Honest boundary (§11.4.6), from the header:** a mutation score measures whether the tests DETECT changed
  behaviour on the changed lines. It does not prove the change correct, does not replace §11.4.108 four-layer
  verification, and does not replace §11.4.185 manual QA. The **threshold's own validity as a gating metric is
  owed** under §11.4.201(8). Portability is asserted by construction: POSIX `sh`, parses under `sh -n` and
  `bash -n`, but no dash/busybox/ksh/mksh/posh exists on this host, so dash-portability is not *proven*.

## Internal behaviour
1. Parses `--diff`, `--threshold-file`, `--map`, `--workdir`, `--quiet`, `--selftest`; a bad combination is exit `2`.
2. Reads the threshold (SKIP if unset) and the kill map (SKIP if no changed file maps).
3. Extracts the new-file changed lines from the diff and resolves each path against the current directory.
4. Establishes the baseline: the kill command must PASS on the unmutated source, otherwise `BASELINE_RED`.
5. Runs the sentinel mutant; if it survives, `KILLER_BLIND`.
6. Generates mutants over the changed lines via the engine, applies each to a copy inside the workdir, runs the
   kill command, and tallies killed/generated.
7. Prints per-file lines (unless `--quiet`), the verdict, and exits. The workdir is removed unless `--workdir` was
   given.

## Paired mutation
`cm_mutation_score_on_diff_mutation_test.sh` is the §1.1 paired mutation (the file the release suite invokes). It
feeds a diff whose kill command is trivially green and requires `BASELINE_RED`, and a diff whose kill command
cannot detect the sentinel and requires `KILLER_BLIND` — proving the two trust refusals fire rather than being
decorative. `--selftest` covers golden-TRUE, golden-FALSE and a blind control in-process.

## Related scripts
- `scripts/gates/lib/shell_mutation_engine.sh` — the POSIX mutation engine.
- `scripts/gates/mutation_score_threshold.txt`, `mutation_score_kill_map.tsv` — protected configuration.
- `scripts/gates/cm_gate_ledger_ratchet.sh`, `cm_rule_binds_to_seam.sh` — the §11.4.227(A)/(C) gate-debt family
  this metric complements.
- `Constitution.md` §1.1, §11.4.108, §11.4.201, §11.4.224 — the anchors.

## Last verified
2026-12-04T19:03:40Z — `sh -n` and `bash -n` both clean; `--selftest` executes its golden-TRUE / golden-FALSE /
blind-control fixtures in a `mktemp` dir. A scored run over a real diff was **not** performed in this pass, so no
threshold-bearing verdict line is quoted here — **UNCONFIRMED** for a scored run:

```text
$ bash -n scripts/gates/cm_mutation_score_on_diff.sh ; echo rc=$?
rc=0
```
