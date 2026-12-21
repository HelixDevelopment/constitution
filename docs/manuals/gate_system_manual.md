# Gate System Manual — `scripts/gates/` (gates, registries, ledger, mutation pairs)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-21T02:00:00Z |
| Status | active |
| Status summary | Reference for the mechanical gate system: what a gate is, the two families, the exit-code contract, the registries, the ledger/ratchet, and the paired-mutation requirement. |
| Authority | The scripts govern. §11.4.227(A) (named-gate ledger + ratchet), §1.1 (mutation-paired gates), §11.4.201 (guards assert the real condition), §11.4.69 (SKIP-with-reason), §11.4.18 (script documentation), §11.4.75 (mechanical enforcement). Where this document and a script disagree, the script is right and this document is wrong. |
| Scope | Universal (§11.4.17). Nothing here names project hardware; every project literally installs this directory. |
| Measured | 2026-12-06, against `scripts/gates/` at the revision of this document. Numbers below are counts taken with `ls`/`grep`/`compute_badges.sh --facts` on that tree, not recollections — and the gate fleet grows with every wave, so **re-derive before quoting** (each count below names its command). |
| Twins | `.html` / `.pdf` not regenerated for this revision (honestly stale, §11.4.106(E)). |

## Table of contents

- [Contents](#contents)
- [1. What a gate is](#1-what-a-gate-is)
- [2. The two gate families](#2-the-two-gate-families)
  - [2.1 The anchor-block propagation family (115 wrappers)](#21-the-anchor-block-propagation-family-115-wrappers)
  - [2.2 The standalone gates (132 scripts)](#22-the-standalone-gates-132-scripts)
- [3. Directory layout](#3-directory-layout)
- [4. The exit-code contract](#4-the-exit-code-contract)
- [5. Command reference](#5-command-reference)
  - [5.1 `gate_ledger.sh` — the ledger engine](#51-gate_ledgersh-the-ledger-engine)
  - [5.2 `cm_gate_ledger_ratchet.sh` — the wired gate](#52-cm_gate_ledger_ratchetsh-the-wired-gate)
  - [5.3 `covenant_propagation_suite.sh` — the batch runner for the family](#53-covenant_propagation_suitesh-the-batch-runner-for-the-family)
  - [5.4 `suite_verdict_set_check.sh` — read a suite's output, not its tally](#54-suite_verdict_set_checksh-read-a-suites-output-not-its-tally)
  - [5.5 `cm_gate_env_reads_allowlisted.sh` — the environment census](#55-cm_gate_env_reads_allowlistedsh-the-environment-census)
  - [5.6 `covenant_propagation_wrappers_generate.sh`](#56-covenant_propagation_wrappers_generatesh)
  - [5.7 Any individual gate](#57-any-individual-gate)
- [6. Registries, in full](#6-registries-in-full)
- [7. The ledger and the ratchet](#7-the-ledger-and-the-ratchet)
  - [7.1 What counts as an implementation](#71-what-counts-as-an-implementation)
  - [7.2 What fails `check`](#72-what-fails-check)
  - [7.3 The denominator](#73-the-denominator)
- [8. Paired mutation (§1.1) — what a valid pair must show](#8-paired-mutation-11-what-a-valid-pair-must-show)
- [9. Gate environment discipline](#9-gate-environment-discipline)
- [10. Honest limits](#10-honest-limits)
- [11. Reference tables](#11-reference-tables)
  - [11.1 Every command in one place](#111-every-command-in-one-place)
  - [11.2 Adding a gate — the shape you must reproduce](#112-adding-a-gate-the-shape-you-must-reproduce)


Related: [gate system task guide](../guides/gate_system_guide.md) · [gate system FAQ](../faq/gate_system_faq.md) · [script companion docs](../../docs/scripts/README.md)

## Contents

- [1. What a gate is](#1-what-a-gate-is)
- [2. The two gate families](#2-the-two-gate-families)
- [3. Directory layout](#3-directory-layout)
- [4. The exit-code contract](#4-the-exit-code-contract)
- [5. Command reference](#5-command-reference)
- [6. Registries, in full](#6-registries-in-full)
- [7. The ledger and the ratchet](#7-the-ledger-and-the-ratchet)
- [8. Paired mutation (§1.1) — what a valid pair must show](#8-paired-mutation-11--what-a-valid-pair-must-show)
- [9. Gate environment discipline](#9-gate-environment-discipline)
- [10. Honest limits](#10-honest-limits)
- [11. Reference tables](#11-reference-tables)

## 1. What a gate is

A gate is an executable script that answers one yes/no question about the tree and **exits
non-zero when the answer is no**. It prints its answer. It is not a linter with a report format
and it is not a CI job: it is a single command that a human or an agent runs and reads.

The three properties that make a script a gate in this repository rather than merely a script
that lives next to gates:

1. **It names itself.** A shell variable `GATE=` (or an echoed literal) holds the `CM-…`
   token. That name is load-bearing twice: it is what the ledger counts (§7) and what a reader
   greps for.
2. **It has a paired mutation test.** `foo.sh` has `foo_mutation_test.sh`, which breaks the
   asserted condition on a throwaway fixture and requires the gate to FAIL (§8, §1.1).
3. **Its non-zero means the asserted condition is false** — not "I could not decide". The
   third answer (`SKIP`, unverified, BLIND) has its own exit code so a reader can never
   mistake "I could not see" for "it is clean" (§4).

Nothing in the system checks property 2 for you at the point you add a gate. The ledger checks
property 1 for every name the governance corpus mentions; property 2 is a review obligation and,
for a landed fix, §1.1 requires the fix commit's own revert as the canonical mutation.

## 2. The two gate families

Measured 2026-12-06T19:27Z: **249 gate scripts** (`scripts/gates/cm_*.sh` minus the `*_mutation_test.sh` and
`*_selftest.sh` companions — the definition the `GATES` badge uses) and **258 mutation tests** (255 under
`scripts/gates/`, 3 under `tests/gates/`), in a directory holding 522 `*.sh` files in total. Derive them:
`bash scripts/badges/compute_badges.sh --facts | grep -E '^(GATES|GATES_PAIRED|MUTATION_TESTS)='` —
the fleet grew by several gates per hour while these lines were written, so a quote without its
snapshot time is already wrong.

### 2.1 The anchor-block propagation family (115 wrappers)

`CM-COVENANT-114-<N>-PROPAGATION`, one per governance anchor that must be present in every
mirror file. Every one of these is the same check with a different anchor number, so per
§11.4.251 the logic lives **once** in `lib/covenant_propagation_engine.sh`, the mutation harness
once in `lib/covenant_propagation_mutation_engine.sh`, and the per-anchor values in the data pack
`covenant_propagation_anchors.tsv` (114 non-comment rows at this revision). Derive both counts:
`ls scripts/gates/cm_covenant_114_*_propagation.sh | grep -vc mutation_test` and
`grep -vc '^#\|^$' scripts/gates/covenant_propagation_anchors.tsv`. (The family has 124
`*propagation*.sh` scripts once the 9 non-`114_` members are counted; the 115 counted here are the
per-anchor `114` wrappers.) The wrapper file
carries **only its own gate name**. It is generated; do not edit it by hand. Regenerate with
`covenant_propagation_wrappers_generate.sh` (§11.4.77: a generated artifact needs a committed
regeneration mechanism).

What it asserts, per §11.4.227(B): the anchor's **block** (its own paragraph, not the bare
literal `11.4.N`) appears **exactly once** in each owned governance carrier, and every such block
is **byte-identical** across the carriers that carry it (§11.4.157 lockstep). A mid-body citation
of the anchor number is a *carrier*, never a block start, and never counts.

A consumer that inherits by a §11.4.35 **pointer** (an "engine rules live in the submodule"
mirror) legitimately carries zero blocks. That is reported as `POINTER-INHERITANCE-SKIP`, an
honest zero, and never as `MISSING` (§11.4.201(1): a check that refuses a correct consumer is
itself the defect).

### 2.2 The standalone gates (132 scripts)

Measured 2026-12-06T19:27Z: **132** gates are neither propagation wrappers nor one of the family engines —
that is every `scripts/gates/cm_*.sh` (minus its `*_mutation_test.sh` / `*_selftest.sh` companion)
that does not end in `_propagation.sh`. Each is one check, written directly. Examples that matter:
`cm_gate_ledger_ratchet.sh` (§11.4.227(A)),
`cm_docs_composite_sync.sh` (§11.4.60), `cm_gate_env_reads_allowlisted.sh` (§11.4.201(6)-(8)),
`cm_evidence_class_at_closure.sh`, `cm_zero_findings_audit_sweep.sh`.

There is also a set of non-gate scripts in the directory that the ledger deliberately excludes
(§7.3): the two propagation engines, `lib/pointer_carrier.sh`, and the wrapper generator.

## 3. Directory layout

```
scripts/gates/
  cm_<name>.sh                  a standalone gate, or a generated propagation wrapper
  cm_<name>_mutation_test.sh    its paired §1.1 mutation test
  lib/                          shared engines (18 files, 13 of them *.sh) — sourced, never run as gates
  fixtures/                     census / needle / reviewer-corpus fixtures for the tests
  *.tsv *.txt                   registries and data packs (see §6)
```

`lib/` at this revision: `chain_control_needle.sh`, `control_needle.sh`,
`covenant_propagation_engine.sh`, `covenant_propagation_mutation_engine.sh`,
`dependency_register.sh`, `execution_record.sh`, `gate_env_census.py`,
`gate_mutation_harness.sh`, `independence_tier.sh`, `instrument_trap_scan.sh`,
`nested_fence_detector.py`, `pointer_carrier.sh`, `seam_tier_table.sh`,
`shell_mutation_engine.sh`, `wiring_sweep_precondition.sh`, plus the mutation engines.

Important: **gate implementations are not confined to this directory.** The ledger scans
`scripts/` recursively, because real gate sites also live in `scripts/hooks/`,
`scripts/multitrack/`, `scripts/doc_integrity/wire/`, `scripts/helix_code/` and `scripts/`.
`CM-CODEGRAPH-SAFE-INDEX-PATH`, for instance, is implemented by
`scripts/codegraph/codegraph_guard.sh` and has no wrapper here. A count that scans only
`scripts/gates/` under-counts implementations and inflates the unimplemented figure.

## 4. The exit-code contract

| Code | Meaning | Who decides |
| --- | --- | --- |
| `0` | PASS — the asserted condition holds | the gate |
| `1` | FAIL — the asserted condition is false | the gate |
| `2` | SKIP / unverified / BLIND, OR a usage error in most gates | the gate |
| `64` | usage error, in a minority of gates (`EX_USAGE`) | the gate |

Code `2` is overloaded by history and you must read the message, not the number. The convention
the family converged on, and which every gate that reports a third state spells out in its own
header, is:

- **PASS** and **FAIL** are the two determinate answers.
- **`SKIP` / `UNVERIFIED` / `BLIND`** means the instrument could not see well enough to answer,
  and is announced with its reason. Measured in `cm_docs_composite_sync.sh`: the formats-export
  switch being OFF yields `SKIPPED (exit 2, UNVERIFIED — NOT a PASS)`; zero class instances
  found yields `SKIPPED (exit 2, UNVERIFIED) — an empty fleet and a clean fleet must not look
  identical` (§11.4.201(6)).

Measured 2026-12-06T19:27Z: **245 of 249** non-mutation scripts contain `exit 2`; **43** contain `exit 64`.
A few gates use neither for usage and exit `1`; read the header. Both numbers move with the fleet —
derive them (`grep -l 'exit 64' scripts/gates/cm_*.sh | wc -l`); do not quote them.

`cm_gate_env_reads_allowlisted.sh` and its siblings go further and print a
`VERDICT: <PASS|FAIL|BLIND> …` line on every run so a consumer parses the verdict rather than the
number. Where a gate prints a verdict line, parse the line.

`gate_ledger.sh` uses its **own** codes, which differ: `0` ok, `1` ratchet/vanished-name failure,
`2` BLIND or usage (§5.1).

## 5. Command reference

### 5.1 `gate_ledger.sh` — the ledger engine

Usage banner (`bash scripts/gates/gate_ledger.sh` with no mode prints `sed -n '1,77p'` of its own file
with the leading `#` of each line stripped, to **stderr**, and exits **2**; because the range starts at
line 1, the banner's first line is the shebang with its `#` removed — `!/usr/bin/env bash` — which is
harmless but looks like a typo):

```
gate_ledger.sh generate <impl-dir> <deferrals-tsv> <corpus-file> [<corpus-file> ...]
gate_ledger.sh check <ledger-file> <baseline-file> <prev-names-file> [<removals-tsv>]
gate_ledger.sh selfcheck <scratch-impl-dir>
gate_ledger.sh nongate-entries
```

| Mode | Args | stdout | Exit |
| --- | --- | --- | --- |
| `generate` | impl tree, deferral registry, ≥1 corpus file | ledger TSV: `<gate>\t<STATUS>\t<evidence>`, STATUS ∈ `IMPLEMENTED`/`DEFERRED`/`UNIMPLEMENTED` | `0` produced · `2` BLIND (unreadable corpus, absent impl-dir, absent deferrals, or **zero** `CM-` tokens extracted — `BLIND-OR-EMPTY`) |
| `check` | ledger, baseline, prev-names, optional removals | `LEDGER: unimplemented=<n> baseline=<b> fails=<f>` plus one `LEDGER-FAIL:` line per breach | `0` within ratchet · `1` any breach · `2` unreadable input |
| `selfcheck` | scratch dir (may be omitted) | control-needle / golden-good / golden-bad / deferred self-test of this tool | `0` · `2` self-test could not run |
| `nongate-entries` | none | one path-suffix per line (the §11.4.227(A) denominator exclusions) | `0` |

Verified `nongate-entries` output at this revision:

```
gates/lib/covenant_propagation_engine.sh
gates/lib/covenant_propagation_mutation_engine.sh
gates/lib/pointer_carrier.sh
gates/covenant_propagation_wrappers_generate.sh
```

The non-gate registry is DATA and overridable by pointing `GATE_LEDGER_NONGATE_FILE` at a file of
path-suffixes. An override that cannot be read is a **REFUSAL**, never a silently empty registry.

### 5.2 `cm_gate_ledger_ratchet.sh` — the wired gate

```
cm_gate_ledger_ratchet.sh [--root <constitution-root>] [--quiet]
```

`--root` defaults to two directories above the script (the real `constitution/` checkout) and
exists so the mutation test can point the same gate at a disposable scratch copy. `--quiet`
suppresses the per-status ledger dump; summary and FAIL lines always print.

Verified run on this tree:

```
$ bash scripts/gates/cm_gate_ledger_ratchet.sh --quiet
CM-GATE-LEDGER-RATCHET: corpus read (corpus = Constitution.md + its status-summary archive docs/amendment-log/status-summary-constitution.md)
LEDGER: unimplemented=0 baseline=0 fails=0
✅ CM-GATE-LEDGER-RATCHET: PASS — every named CM-* gate is implemented-or-deferred within the checked-in monotone-decrease baseline; no uncited vanished name
$ echo $?
0
```

It reads five inputs relative to `--root`: `Constitution.md` (plus the status-summary archive when
the preamble names one; an unresolvable pointer is BLIND, exit 2), the `scripts/` tree,
`gate_ledger_deferrals.tsv`, `gate_ledger_baseline.txt`, `gate_ledger_prev_names.txt`, and
optionally `gate_ledger_removals.tsv`.

### 5.3 `covenant_propagation_suite.sh` — the batch runner for the family

```
covenant_propagation_suite.sh gates [--root <consumer-root>]
covenant_propagation_suite.sh mutations
```

Runs every gate named in the data pack, plus three extra entries of its own
(`CM-COVENANT-PROPAGATION-ENGINE-SELFTEST`, `…-SUITE-ACCOUNTING`, `…-VERDICT-SET-CHECK`), and
prints one `<gate> <rc> <verdict>` line each. Exit `0` every entry zero · `1` any entry non-zero ·
`2` environment error.

Verified on this checkout 2026-12-06 (the submodules are initialised here, so 47 carriers are
audited — the earlier non-recursive-clone example below is kept only as a shape):

```text
$ CONSUMER_ROOT=$PWD bash scripts/gates/covenant_propagation_suite.sh gates --root "$PWD"
CM-COVENANT-114-299-PROPAGATION      0     4 single-block-PRESENT, 2 POINTER-INHERITANCE-SKIP, 0 MISSING/DUPLICATED, 0 DIVERGENT (anchor 11.4.299) …
suite(gates): 117 entries, 117 exit-0, 0 non-zero — over 47 carrier(s)
$ echo $?
0
```

The count is part of the claim (§11.4.6): a green suite over six carriers is not a green suite
over a fully populated checkout. The suite says so itself, on every run — on a **non-recursive
clone** it prints a NOTE saying most carriers live inside uninitialised submodules and are NOT
audited, and its line then reads fewer carriers (`over 6 carrier(s)` on such a clone). Whatever the
carrier count, quote it with the verdict.

### 5.4 `suite_verdict_set_check.sh` — read a suite's output, not its tally

```
suite_verdict_set_check.sh --profile covenant-gates|credscan-suite --rc <n> [--file <out>]
```

Reads the output of a self-reporting suite and accepts it only when the suite's **closed set of
named verdict lines** is present and agrees with its own tally. Prints one
`VERDICT-SET: VALID — …` line, or one `VERDICT-SET: INVALID [<rule id>] — <reason>` line per broken
rule. Exit `0` VALID · `1` INVALID · `2` usage / unreadable input. Why it exists: a consumer that
reads only the exit code and the summary tally can be silenced through the suite's own reporting
channel — both defeats are documented with reviewer mutant ids (`RX1`, `RX3`) in its header.

### 5.5 `cm_gate_env_reads_allowlisted.sh` — the environment census

```
cm_gate_env_reads_allowlisted.sh [--root DIR] [--allowlist FILE] [-h]
```

`--root` defaults to the repository the gate lives in; `--allowlist` defaults to
`<root>/config/gate_env_allowlist.tsv`. Exit `0` PASS · `1` FAIL (uncovered read, or a stale
allowlist row) · `2` BLIND / config error. Verified run 2026-12-06:

```text
$ bash scripts/gates/cm_gate_env_reads_allowlisted.sh
UNRESOLVED-SOURCE scripts/gates/cm_tracked_symlink_not_absolute.sh:372 "$ROOT/$LIB_REL"
VERDICT: BLIND CM-GATE-ENV-READS-ALLOWLISTED: 1 source statement(s) cannot be resolved to a file (UNRESOLVED-SOURCE above): the closure would silently omit them
$ echo $?
2
```

The passing shape is `VERDICT: PASS CM-GATE-ENV-READS-ALLOWLISTED: gates=<n> reads=<n> guarded=<n>
allowlisted=<n> uncovered=0 stale=0 needle=ok` with exit `0`; the run above is the honest third
answer instead — one `( . "$ROOT/$LIB_REL" )` in `cm_tracked_symlink_not_absolute.sh` sources a
library through a variable the census cannot resolve to a file, so the gate refuses to claim a
closure it cannot see (§11.4.201(6): “could not resolve” is never a PASS). Re-run it before
quoting either shape; a stale `gates=206` in this spot was a 2026-12-04 measurement.

### 5.6 `covenant_propagation_wrappers_generate.sh`

```
covenant_propagation_wrappers_generate.sh           # (re)write every wrapper
covenant_propagation_wrappers_generate.sh --check   # verify, write nothing
```

`--check` exits `1` on any drift. Verified `rc=0`,
`PASS — every wrapper matches the data pack`.

### 5.7 Any individual gate

`cm_<name>.sh [--root <dir>] [--quiet]` is the common shape; the authoritative list of a gate's
flags is its own header. Read it rather than guessing:

```
$ bash scripts/gates/cm_covenant_114_162_propagation.sh --help
```

Two real caveats on `--help`:

- `cm_docs_composite_sync.sh` and most standalone gates print `sed -n '2,Np'` of their own header,
  which is correct and exits `0`.
- The **generated propagation wrappers** print `sed -n '1,60p'` of the whole file (the range lives
  in the shared engine), and the wrapper's own doc block is shorter than 60 lines. So `--help` on
  a wrapper dumps about thirteen lines of executable source after the documentation, starting with
  `!/usr/bin/env bash`. It still exits `0`. Measured 2026-12-04; this manual states it rather than
  papering over it.

## 6. Registries, in full

| File | Schema | Rows at this revision | Consumed by |
| --- | --- | --- | --- |
| `covenant_propagation_anchors.tsv` | anchor number + role fields for the propagation family | 114 | the wrapper generator, `covenant_propagation_suite.sh` |
| `gate_ledger_baseline.txt` | a bare non-negative integer | contents: `0` | `cm_gate_ledger_ratchet.sh` → `gate_ledger.sh check` |
| `gate_ledger_deferrals.tsv` | `<gate>\t<tracked-item-id>[\t<note>]` | 569 | `gate_ledger.sh generate` (DEFERRED classification) |
| `gate_ledger_prev_names.txt` | one gate name per line (the previous full set) | 599 | `gate_ledger.sh check` (vanished-name detection) |
| `gate_ledger_removals.tsv` | `<gate>\t<removal-citation>` | 14 | `gate_ledger.sh check` (legal retirement) |
| `gate_first_refusal.tsv` | first-refusal registry, FR-022 (§11.4.115(F)) | see file | `cm_first_refusal_observed.sh` |
| `rule_seam_bindings.tsv` | `<rule-anchor>\t<seam-id>\t<gate-token>` | see file | `cm_rule_binds_to_seam.sh` |
| `wiring_seam_files.tsv`, `wiring_data_dispatch.tsv` | wiring-sweep data | see files | `lib/wiring_sweep_precondition.sh` |
| `wiring_sweep_result.tsv` (UNTRACKED, ignored) | one tree state's sweep result; never committed. A consumer produces a fresh one into a scratch path (`wiring_sweep_produce`) and judges it against the live fingerprint | generated | `lib/wiring_sweep_precondition.sh` |
| `uncovered_capability_gaps.tsv` | recorded uncovered capability gaps | see file | §11.4.270-class gates |
| `mutation_score_threshold.txt` | an integer 0-100 **or** `OPERATOR_DECISION_PENDING` | contents: `OPERATOR_DECISION_PENDING` | `CM-MUTATION-SCORE-ON-DIFF` |
| `mutation_score_kill_map.tsv` | `<source-path>\t<kill-command-template>` | header only | `CM-MUTATION-SCORE-ON-DIFF` |
| `escape_ratchet_baseline.txt` | the §11.4.238 escape-count baseline | see file | the escape ratchet |

Two of these are worth understanding before you touch them:

**`gate_ledger_baseline.txt` reading `0` is the strong state, not an unset one.** It means the
unimplemented count is zero and therefore cannot legally grow at all: the very next named gate
without an implementation *or* a registered deferral fails the build.

**`mutation_score_threshold.txt` reading `OPERATOR_DECISION_PENDING` is deliberate.** While that
token stands, the mutation-score gate reports SKIP with reason `operator_decision_pending` and
exits `0`. It neither passes silently nor refuses: refusing against an un-chosen threshold would
be a false-positive refusal (§11.4.201(1)), and inventing a percentage would be the unvalidated
gating metric §11.4.201(8) forbids.

## 7. The ledger and the ratchet

§11.4.227(A): every `CM-*` token named in the governance corpus must be, at every build, either
**IMPLEMENTED** (the token appears structurally inside a real executable `.sh` gate site) or
covered by a **REGISTERED DEFERRAL** pointing at a tracked item. Anything else is
`UNIMPLEMENTED`, and the unimplemented count is a checked-in, **monotone-decreasing** ratchet.

### 7.1 What counts as an implementation

- The token must be found **inside an executable `*.sh` file** under the implementation tree.
  Every real gate site assigns its own name to a `GATE=` variable or an echoed string.
- A `*.md` file that mentions the token is a **carrier** and never counts (§11.4.201(7)(a)).
- A `*_mutation_test.sh` sibling that references the same token is the gate's own harness, not the
  gate, and is excluded.
- The match is **boundary-anchored**: `(^|[^A-Z0-9-])<token>([^A-Z0-9-]|$)`. A bare substring
  match would let `CM-COVENANT-114-N` match inside `CM-COVENANT-114-N-PROPAGATION`; that exact
  false-positive was found live while generating the first real ledger.
- **Tracked-ness is part of the instrument.** A `.sh` file that exists only in the working tree is
  not an implementation site, because a fresh clone does not contain it. Counting one is a
  *phantom ratchet advance*. Measured defect that motivated the rule: two never-committed files
  under `scripts/gates/` minted one IMPLEMENTED row and the ledger reported
  `unimplemented=418 baseline=419`, an advance, while a clone measured 419.
- "Tracked" means **index-tracked** (`git ls-files`). A tracked but *modified* file still counts;
  dropping it would be a false-positive refusal. Nested repositories are honoured, so a gate
  living inside a submodule is not falsely dropped.

### 7.2 What fails `check`

- `unimplemented > baseline`.
- A gate name present in `prev_names` but **absent** from the new ledger with **no removal
  citation** in `removals.tsv`. This closes the delete-the-name-to-lower-the-count channel.

### 7.3 The denominator

Not every `*.sh` beside gates is a gate. Libraries, generators and pointer/carrier helpers are
registered (`nongate-entries`, §5.1) and excluded from the count. They are **registered, not
retired**: the files stay live and are still reviewed.

## 8. Paired mutation (§1.1) — what a valid pair must show

A gate whose asserted condition can be broken without the gate failing is decoration. The paired
test must demonstrate five things, and `lib/gate_mutation_harness.sh` enforces the shape:

| # | Requirement |
| --- | --- |
| 0 | **BASELINE** — the named assertion PASSes before the mutation, or there is nothing to flip |
| 1 | **MUTATED** — that *same named* assertion flips to FAIL, read by id, never "some assertion changed" |
| 1b | **SURGICAL** — the named *stable* assertions do not move, so the flip is attributable to the mutation rather than to general breakage |
| 2 | **RESTORED** — the named assertion returns to PASS. A one-way flip is not a pair |
| 3 | **UNTOUCHED** — the tracked file is byte-identical before and after (§11.4.84). Mutations run on an out-of-repo copy |

Two further rules the harness and the reviews enforce:

- **Behavioural, not textual.** A mutation whose diff only deletes the literal strings the gate
  greps for is a refused tautology: it proves the gate can read its own source, not that it can
  catch the defect. The harness runs a parse check so a "flip" can never be a syntax error.
- **The canonical mutation for a landed fix is the fix commit's revert** (§11.4.115(F)).

Two output styles exist, and both are valid evidence:

```
=== MUTATION PAIR VALID ===
```
```
META PASS: M1 backdated docs/Issues.html FAILs (rc=1)
META: PASS — CM-DOCS-COMPOSITE-SYNC is load-bearing: 5 mutations FAIL the gate, and 3 golden-FALSE/unverified cases are correctly NOT reported as PASS.
```

Both verified 2026-12-04 on this tree, `rc=0`.

## 9. Gate environment discipline

A gate verdict must not be changeable by an ambient environment variable. Every variable a
verdict-bearing gate reads must be **either** routed through `scripts/lib/gate_env_override.sh`
(`cm_gate_env_set`, honoured only under `HELIX_TEST_MODE=1`, a temp-root path, or a trusted
production path) **or** listed with a kind from a closed set and a justification in
`config/gate_env_allowlist.tsv`. `cm_gate_env_reads_allowlisted.sh` (§5.5) enforces it against a
static census (`lib/gate_env_census.py`), and needles the census before believing it: a blind
needle, or zero census rows over the real gates, is BLIND, never PASS.

## 10. Honest limits

- **Script documentation is now complete; keep it that way.** §11.4.18 asks for a
  `docs/scripts/<name>.md` companion per script. Measured 2026-12-06T19:27Z: **497** `docs/scripts/cm_*.md`
  exist and **all 249** gates carry their own companion — the gap that this section used to name is
  closed. Derive the gap: for each gate `scripts/gates/cm_x.sh`, test for `docs/scripts/cm_x.md`; a gate
  landed without one re-opens it. (The 2026-12-04 note in this spot claimed **4** documented gates out of
  224; that count was already wrong when it was written.)
- **There is no single "run every gate" entry point.** No CI workflow at the repository root
  invokes `scripts/gates/`. The propagation family has a batch runner (§5.3); the other gates are
  invoked individually, or by whatever consumer harness calls them. Whatever aggregate number you
  want, you assemble it.
- **A gate proves one thing.** `CM-DOCS-COMPOSITE-SYNC` passing does not mean the documents are
  *correct*, only that the siblings are no older than the source. `CM-GATE-LEDGER-RATCHET`
  passing does not mean the gates work, only that each named one has an implementation site or a
  registered deferral. Each gate's header states its own boundary; read it.
- **mtime-parity checks are sensitive to sub-second skew.** `cm_docs_composite_sync.sh` compares
  with bash `-ot`, which is nanosecond-precision. A fresh `git checkout` / worktree writes a
  `.md` and its `.html` a few milliseconds apart in checkout order, so an in-sync pair can be
  reported `STALE` purely because the `.html` was written 6 ms before the `.md`. Measured on this
  worktree 2026-12-04: `docs/Issues.html` was 6,000,019 ns older than `docs/Issues.md` and the
  gate reported four `STALE` violations. Treat a first-run `STALE` on a fresh checkout as
  *unproven*, not as proof of staleness, and re-run the export before believing it.
- **The gate's own `--help` is a `sed` range.** For most gates it prints a hand-maintained slice of
  the file; the slice can drift from the real flag parser. The parser is the authority.
- **The mutation harness is `sh`, not `bash`.** `lib/gate_mutation_harness.sh` declares
  `#!/bin/sh`; the gates and tests that use it are bash. Do not assume bash-isms are available
  inside the harness itself.

## 11. Reference tables

### 11.1 Every command in one place

| Command | Purpose | Exit codes |
| --- | --- | --- |
| `bash scripts/gates/cm_<name>.sh [--root DIR] [--quiet]` | run one gate | `0` PASS · `1` FAIL · `2` SKIP/BLIND or usage · `64` usage in a minority |
| `bash scripts/gates/cm_<name>_mutation_test.sh` | prove that gate is load-bearing | `0` pair valid · non-zero on any missed step |
| `bash scripts/gates/gate_ledger.sh` | no mode: print usage | `2` |
| `bash scripts/gates/gate_ledger.sh generate <impl-dir> <deferrals.tsv> <corpus…>` | build a ledger TSV | `0` · `2` BLIND |
| `bash scripts/gates/gate_ledger.sh check <ledger> <baseline> <prev> [<removals>]` | ratchet + vanished-name check | `0` · `1` · `2` |
| `bash scripts/gates/gate_ledger.sh selfcheck [<scratch>]` | self-test the ledger tool | `0` · `2` |
| `bash scripts/gates/gate_ledger.sh nongate-entries` | print the non-gate exclusion registry | `0` |
| `bash scripts/gates/cm_gate_ledger_ratchet.sh [--root DIR] [--quiet]` | the wired ratchet gate | `0` PASS · `1` FAIL · `2` BLIND |
| `bash scripts/gates/covenant_propagation_suite.sh gates [--root DIR]` | run the propagation family | `0` · `1` any non-zero entry · `2` env error |
| `bash scripts/gates/covenant_propagation_suite.sh mutations` | run every family mutation test | as above |
| `bash scripts/gates/covenant_propagation_wrappers_generate.sh [--check]` | regenerate / verify wrappers | `0` · `1` drift |
| `bash scripts/gates/suite_verdict_set_check.sh --profile … --rc N [--file F]` | accept a suite output only if its verdict set is closed and agrees | `0` VALID · `1` INVALID · `2` usage |
| `bash scripts/gates/cm_gate_env_reads_allowlisted.sh [--root] [--allowlist]` | census gate env reads | `0` PASS · `1` FAIL · `2` BLIND |

### 11.2 Adding a gate — the shape you must reproduce

```bash
#!/usr/bin/env bash
# cm_my_check.sh — CM-MY-CHECK gate (§11.4.N).
#
# ── Purpose ────────────────────────────────────────────────────────────────
# What condition, asserted where, and what FAIL means.
# ── Usage ──────────────────────────────────────────────────────────────────
#   cm_my_check.sh [--root <dir>]
# ── Exit codes ─────────────────────────────────────────────────────────────
#   0 PASS · 1 FAIL · 2 BLIND / usage.
set -u
GATE="CM-MY-CHECK"
# … the check …
# on PASS: echo "✅ $GATE: PASS — <the count, because the count is part of the claim>"; exit 0
# on FAIL: echo "❌ $GATE: FAIL — <what, and the remedy>"; exit 1
# on BLIND: echo "⚠ $GATE: SKIPPED (exit 2, UNVERIFIED — NOT a PASS) — <reason>"; exit 2
```

Then `cm_my_check_mutation_test.sh` (§8), then register the name if the corpus mentions it —
which it will, because a gate whose name the corpus never mentions has no anchor asking for it.
