# chain_control_needle.sh — the shared control-needle helper that makes an absence evidence

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-05 |
| Last modified | 2026-12-19T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why a bare-literal needle is not enough — three measured traps](#why-a-bare-literal-needle-is-not-enough-three-measured-traps)
- [Carrier decision table and seam scope](#carrier-decision-table-and-seam-scope)
- [Public API](#public-api)
- [The runtime oracle (round 5)](#the-runtime-oracle-structural-replacement-v3)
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

## The runtime oracle (structural replacement, v3)

A lexical scan of arbitrary bash cannot decide what the code does at run time. Round 4 drove 162 reviewer fixtures through the carrier stripper and found 17 false PASS and 7 false FAIL, and the class is unbounded (discarded heredocs, dead branches, `eval`, `unset -f`, embedded programs). So the verdict of a gate that certifies a **reader's seam** (the A5 assertions of `cm_control_needle_required.sh` and `cm_mechanism_observed_refusing.sh`) is decided by running it, with the lexical stripper kept only as a cheap pre-filter.

| Oracle | Lexical pre-filter | Result |
| --- | --- | --- |
| BLIND (no isolation, cannot source, budget exceeded, poisoned tool called, unparsable, seam absent, repetitions disagree, an oracle control or the per-reader canary failed) | any | `INSTRUMENT_BLIND` |
| EMIT | any | `PRESENT` (an observed emission is not vetoed by a source scan) |
| NOEMIT | ABSENT | `ABSENT` |
| NOEMIT | PRESENT or BLIND | `INSTRUMENT_BLIND` |

**Isolation (a class, not a list).** Each drive runs in its own bubblewrap sandbox whose root is built up from `/usr`, `/etc` and the usual symlinks, read-only; there is no `/run`, `/var`, `/home` or runtime directory, so no D-Bus or other host service socket exists. All namespaces are unshared (user, ipc, pid, net, uts, cgroup), capabilities are dropped, the environment is cleared, and the only writable place is `/work`. Network clients, privilege tools and the host-service tools (`systemd-run`, `busctl`, `dbus-send`, `gdbus` and others) are poisoned by mounting a stub over the real binary and first on `PATH`, so an absolute path reaches the stub too; calling one makes the result BLIND. The isolation probe proves this by trying it from inside (write outside the scratch directory, find a socket, reach a host loopback listener, run `systemd-run`/`busctl`/`dbus-send`, compare namespace ids, call a poisoned absolute path); the word `bwrap` on `PATH` proves nothing. When the probe fails the detail says `isolation=none` with the reason and **the reader is never run**: the verdict is `INSTRUMENT_BLIND`.

**The verdict is decided outside the reader's shell.** There is no marker file, transcript file or positional parameter the reader can reach. The sandboxed bash prints a fixed `CN-BEGIN` line after the reader was sourced; the parent counts only what follows on stdout and stderr, which the sandbox does not mount. After sourcing, the harness enters POSIX mode, unsets every function named like a bash builtin and `command_not_found_handle`, clears traps and xtrace, and only then tests the seam with `declare -F`. Bash's own diagnostics (`file: line N: ...`, `command not found`, `numeric argument required`) and xtrace lines are not the seam talking and are dropped before counting. A per-reader canary (an undefined seam name through the same path) must report absent and print nothing. Every drive is repeated three times (`CN_ORC_REPS`) and the repetitions must agree: a seam that depends on `$RANDOM` or the clock is BLIND. After the first drive that does not run cleanly the remaining drives are skipped. The oracle proves itself on every process start through the same path with synthetic readers (positive control on stdout and stderr, negative control, source-time output on stdout and stderr, bash diagnostics, xtrace, a reader that shadows the shell's own commands, an absent seam).

**Residuals, stated honestly.** (1) A verdict holds for the probe drives only (`scripts/gates/lib/cbg_seam_drives.sh`, seven drives for `cbg_validate_waiver`); a seam that emits under another input is reported NOEMIT, which is never PASS. (2) A reader that detects the sandbox itself (the fake HOME, the namespaces, `/proc/1/comm`) can behave differently there than in its real gate and defeats the oracle; the library no longer adds a tag of its own. (3) A reader written to defeat this oracle (it shadows `set` and `unset` after turning POSIX mode off, or kills the harness) is out of scope: the run is confined and never PASS by default, but not proven impossible. (4) The oracle proves "printed under these drives", not that the printing is the right behaviour: §11.4.108 still owes the end-to-end run. (5) A NOEMIT reader whose source mentions the code is BLIND, not FAIL: conservative, never a false PASS. A seam wired through a `printf` format or a helper outside its body is decided by what it prints at run time (EMIT, any lexical result, is PRESENT). (6) The poison list is data (`_cn_orc_poison_tools`); a tool not on it is not intercepted, but its reach is limited by the sandbox, not by the list.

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

2026-12-19 (v3, worktree wt-needle6) — executed: selftest under `sh`, `dash` and `bash` each `SELFTEST-SUMMARY bad=0`; `chain_control_needle_fixtures_test.sh` `FIXTURES-SUMMARY ok=362 bad=0`; oracle and mutation results are in their own docs. Not run: the standalone canon gates test and a replay of every reviewer reader against v3 (owed).