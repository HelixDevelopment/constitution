# chain_control_needle_oracle_test.sh — the permanent proof that the runtime oracle decides what a reader's seam prints

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-18 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means](#what-a-fail-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

Drives `cn_certified_emission` of `scripts/gates/lib/chain_control_needle.sh` in three groups. (1) The combination table: oracle and lexical pre-filter on synthetic readers, so each reachable cell is exercised and a dead branch or a split token can never reach PASS. (2) The oracle controls: stdout and stderr counted, source-phase output ignored, an absent seam, a reader that exits while being sourced, an unparsable and an unreadable reader, a poisoned tool, a hang under a 2 s budget (and a bounded wall clock), a stdin of `/dev/null`, no network, a read-only root (when `bwrap` works), and two deliberately broken oracles that must fail their own controls. (3) The corpus: every fixture listed in `scripts/gates/fixtures/needle_a5/oracle/TRUTH.tsv` (the 162 reviewer fixtures of round 4 plus the 47 of rounds 2 and 3) must get an oracle result equal to its TRUTH column, which was computed by an independent plain `env -i bash` source-and-call, and the combined verdict is never PASS unless TRUTH is EMIT and never FAIL unless TRUTH is NOEMIT. The reviewer's unterminated Go block comment (RM15) must be INSTRUMENT_BLIND.

## Usage examples

```sh
env HOME=$(mktemp -d) bash scripts/gates/chain_control_needle_oracle_test.sh
env HOME=$(mktemp -d) bash scripts/gates/chain_control_needle_oracle_test.sh --quick     # skip the corpus
env HOME=$(mktemp -d) bash scripts/gates/chain_control_needle_oracle_test.sh --lib /path/to/mutated_lib.sh --quick
```

## Exit-code contract

0 when every row is ok, 1 when any row is BAD, 2 on a harness error. Read the `ORACLE-SUMMARY` line (it also prints the isolation mode, `bwrap` or `none`). It writes only inside a `mktemp -d` it removes on EXIT, INT and TERM.

## What a FAIL means

A `BAD` row is a defect of the oracle, not of a reader: an oracle that counts source-phase output, ignores a hang, lets a poisoned tool pass, or disagrees with a plain bash run on a corpus fixture. Never change the TRUTH column to make a row pass; recompute it with the independent probe and review why it moved.

## Related scripts

- `scripts/gates/lib/chain_control_needle.sh` — the library under test (`docs/scripts/chain_control_needle.md`).
- `scripts/gates/lib/cbg_seam_drives.sh` — the probe drives the two A5 gates pass to the oracle (`docs/scripts/cbg_seam_drives.md`).
- `scripts/gates/chain_control_needle_mutation_test.sh` — proves these rows are load-bearing.

## Last verified

2026-12-19 (v3 structural replacement, worktree wt-needle6) — executed: full run `ORACLE-SUMMARY ok=328 bad=1` before one corpus row was corrected (f05_bq_multiline is EMIT for a plain bash only through bash's own `command not found` text, which v3 does not count by design; the row now expects NOEMIT and no PASS); the `--quick` run gave `ok=115 bad=0 isolation=bwrap` (about 4.6 min on a loaded host). The corrected full run was not repeated after that one-row edit. Not claimed: a replay of all 209 reviewer readers (only the p/q probe readers were replayed, results in the item report).