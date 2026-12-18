# chain_control_needle.sh — the shared control-needle helper that makes an absence evidence

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-05 |
| Last modified | 2026-12-18T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why a bare-literal needle is not enough — three measured traps](#why-a-bare-literal-needle-is-not-enough-three-measured-traps)
- [Carrier decision table and seam scope](#carrier-decision-table-and-seam-scope)
- [Public API](#public-api)
- [The runtime oracle (round 5)](#the-runtime-oracle-round-5)
- [Consumed by](#consumed-by)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Tracker item to file (CON-PENDING-NEEDLE-GATES)](#tracker-item-to-file-con-pending-needle-gates)
- [Last verified](#last-verified)

## Overview

A POSIX-sh library (`#!/bin/sh`) mechanising §11.4.201(7)(b): **a null is not evidence until a control
needle proves the instrument can see through the same path.** Every absence a gate reports must cite a
class-matched needle result; a zero with no needle is reported as `INSTRUMENT_BLIND`, never as a clean
artifact.

The reason is stated in the header and is the most important sentence in the file: *a blind instrument and a
genuinely clean artifact return the identical quiet zero*, so "0 hits" alone can never distinguish "the
thing is not there" from "I could not have seen it".

## Why a bare-literal needle is not enough — three measured traps

§11.4.201(7)(b) requires the needle to share the certified query's **load-bearing features**. A literal
needle certifies only the layers a literal crosses. Three traps measured on this host with `ugrep 7.8.4`,
each of which a literal needle sails straight through while the real query dies:

| Trap | Measurement |
| --- | --- |
| **Anchoring** | `^\[PASS\]` counted **1** against a file holding **three** present `[PASS]` verdicts, because two were indented. The answer was an artifact of the anchor, not of the content. |
| **ERE dialect** | `foo\|bar` counted **0** against a file holding both `foo` and `bar`: under ERE `\|` is a LITERAL pipe, so the query searched for a string nobody wrote. `foo\|bar` counted **2**. |
| **Pipeline** | `grep -q X file \| head -1` reports status 0 even when grep found nothing — a pipeline returns its **last** stage's status. |

This is why the same file must provide both a live needle runner (`cn_count`) and the class-matching
predicates (`cn_pattern_class`, `cn_needle_covers`) rather than a single "does the needle match" helper.

## Carrier decision table and seam scope

`cn_count_noncarrier` strips carriers per property before counting. The language is decided by the target's file extension only (`*.go` is Go, everything else is shell); there is no ambient language or scope variable. For shell the stripper is a real tokenizer (quotes, `$( )`, `${ }`, `$(( ))`, `[[ ]]`, backticks, here-documents, `case`, line continuations): whole-line and trailing comments and the bodies of `:` / `true` here-documents are carriers; text in quotes, `${#x}`, `*)` case arms and bodies of other here-documents are code. For Go it is a line lexer (block comments, raw strings, rune and string escapes). A construct the tokenizer does not model, and any unterminated quote, frame, here-document, seam or case, produces a BLIND marker: the count is `INSTRUMENT_BLIND`, never a guessed classification. Seam identity is a scope ARGUMENT of the `*_scoped` entry points (shell only, one regular-file target): both the needle and the query are confined to that function's body (the last top-level definition wins; `function NAME`, `function NAME()`, `NAME ()` and `NAME()` headers), an absent seam is BLIND. Documented boundaries (recorded in the fixture MANIFEST as `DOCUMENTED-BOUNDARY`): a here-document body discarded by `cat >/dev/null` and a comment inside a quoted embedded program are classified as code by the table. The self-test carries a fixture for each shape (`CAR-*`, `SCOPE-*`); `scripts/gates/chain_control_needle_fixtures_test.sh` runs 47 shell and 13 Go permanent fixtures; `scripts/gates/chain_control_needle_mutation_test.sh` mutates the library.

## Public API

| Function | Purpose |
| --- | --- |
| `cn_pattern_class` | classify a query by the layers it crosses (anchoring, dialect, quoting, encoding) |
| `cn_needle_covers` | does this needle share the query's load-bearing features? |
| `cn_count` | run a needle and return the count, with the **exit status captured directly, never through a pipeline** |
| `cn_count_noncarrier` / `cn_count_noncarrier_scoped <scope>` | the same count over carrier-stripped text; CN_RC is 2 (never 1) when the stripper cannot classify a file or the count pass errors (invalid pattern) |
| `cn_certified_absence` / `cn_certified_absence_noncarrier` / `cn_certified_absence_noncarrier_scoped <scope>` | certify an absence with a class-matched control needle |
| `cn_certified_emission <seam> <flags> <needle> <query> <pos-token> <reader> [drive...]` | the **runtime oracle**: source the reader in a sandboxed bash, call the seam under the drives, judge what it printed (sets `CN_RESULT`, `CN_ORACLE_RESULT`, `CN_LEXICAL_RESULT`) |

The direct-status rule is load-bearing: `cn_count` is the one place in the chain gates where a pipeline's
status cannot be mistaken for the command's.

## The runtime oracle (round 5)

A lexical scan of arbitrary bash cannot decide what the code does at run time. Round 4 drove 162 reviewer fixtures through the carrier stripper and found 17 false PASS and 7 false FAIL, and the class is unbounded (discarded heredocs, dead branches, `eval`, `unset -f`, embedded programs). So the verdict of a gate that certifies a **reader's seam** (the A5 assertions of `cm_control_needle_required.sh` and `cm_mechanism_observed_refusing.sh`) is decided by running it, with the lexical stripper kept only as a cheap pre-filter.

| Oracle | Lexical pre-filter | Result |
| --- | --- | --- |
| BLIND (cannot source, budget exceeded, poisoned tool called, unparsable, seam absent, an oracle control failed) | any | `INSTRUMENT_BLIND` |
| EMIT | PRESENT or BLIND | `PRESENT` |
| EMIT | ABSENT | `INSTRUMENT_BLIND` (run time and source disagree) |
| NOEMIT | ABSENT | `ABSENT` |
| NOEMIT | PRESENT or BLIND | `INSTRUMENT_BLIND` |

Neither half decides PASS alone. The sandbox: a fake `HOME` and `TMPDIR` inside a private scratch directory, `env -i`, a `PATH` that starts with a poison directory (curl wget nc ssh scp git sudo docker podman systemctl), stdin `/dev/null`, a wall-clock budget under `timeout`, and, when `bwrap` works on the host (probed with a write-must-fail control), a read-only view of the file system, no network and its own pid and ipc namespaces. Without `bwrap` the detail prints `isolation=none`. Output produced while the reader is being **sourced** is discarded; only what the seam prints when **called** counts. The oracle proves itself on every process start through the same path (positive control on stdout and stderr, negative control, a source-time-only emitter, an absent seam).

**Residuals, stated honestly.** (1) A verdict holds for the probe drives only (`scripts/gates/lib/cbg_seam_drives.sh`, seven drives for `cbg_validate_waiver`); a seam that emits under another input is reported NOEMIT, which is never PASS. (2) A reader that behaves differently when sourced by the oracle than by its real gate defeats it. (3) The poison directory is a `PATH` poison: an absolute path such as `/usr/bin/curl` is not intercepted, only the network namespace stops it, and only when `bwrap` works. (4) The oracle proves "printed under these drives", not that the printing is the right behaviour: §11.4.108 still owes the end-to-end run. (5) A NOEMIT reader whose source mentions the code (a dead branch, a comment-adjacent construct) is BLIND, not FAIL: 31 of the 105 NOEMIT fixtures of the permanent corpus are BLIND for that reason; that is conservative, never a false PASS. Measured on the 209-fixture corpus: 96 EMIT all PASS, 74 NOEMIT FAIL, 31 NOEMIT BLIND, 8 not callable BLIND; no false PASS and no false FAIL.

## Consumed by

- the evidence-chain gates `cm_chain_integrity_detects_alteration.sh` and `cm_chain_entry_union_rule.sh`;
- the two A5 gates `cm_control_needle_required.sh` (CNR-A5-WIRED-AT-SEAM) and `cm_mechanism_observed_refusing.sh` (MOR-A5-WIRED-AT-SEAM), through `cn_certified_emission`;
- `control_needle.sh`, which **sources** this file rather than forking its pattern classifier (§11.4.251).

## What a wrong result means

1. **A zero reported without a needle citation** — the gate is asserting an absence it never proved
   observable. §11.4.201 requires `INSTRUMENT_BLIND` instead.
2. **A needle that does not share the query's class** — the needle certified a narrower path than the real
   query crosses, so the zero says nothing about the real query (the anchoring and ERE-dialect traps).
3. **A status read through a pipeline** — the rc belongs to the last stage. This is the trap that makes a
   failing probe look successful.

## Related scripts

- `scripts/gates/lib/control_needle.sh` — judges a **recorded** control result; sources this file.
- `scripts/gates/lib/instrument_trap_scan.sh` — the five-class matcher for the same traps, statically.
- `docs/scripts/control_needle.md`, `docs/scripts/instrument_trap_scan.md` — their guides.
- `Constitution.md` §11.4.201(6)(7)(b)(7)(c), §11.4.251.

## Tracker item to file (CON-PENDING-NEEDLE-GATES)

No tracker id exists yet; commits carry the placeholder `Roadmap-Item: CON-PENDING-NEEDLE-GATES`. Text to file (Type Task, Status In progress): "Wire the control-needle codes `control_needle_ABSENT` and `control_needle_BLIND` and the refusal text `mechanism_NEVER_OBSERVED_REFUSING` into `cbg_validate_waiver` in `scripts/lib/critical_blocker_gate.sh` (owed: today it prints `REFUSED <code>` only, so the two A5 assertions are a certified FAIL by the run-time oracle); then re-run both gates and the oracle corpus; replace the placeholder trailer with the real id."

## Last verified

2026-12-19 (round 5) — executed in `/mnt/DATA7TB/helix-work/wt-needle5`: selftest under `sh`, `dash` and `bash` each `SELFTEST-SUMMARY bad=0`; `chain_control_needle_fixtures_test.sh` `FIXTURES-SUMMARY ok=362 bad=0`; `chain_control_needle_oracle_test.sh` `ORACLE-SUMMARY ok=243 bad=0 isolation=bwrap`; `chain_control_needle_mutation_test.sh` 88 mutants, 86 killed, 2 documented equivalent, 0 survived.
