# Release readiness — helixconstitution-v73.5 (next tag)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-03T20:58:38Z |
| Last modified | 2026-12-03T22:43:53Z |
| Status | preparation only — no tag has been cut, no §11.4.40 retest has run |
| Snapshot | `main` at `22fd0ef081c02489513a0dea02dd02a50c2ff046` (`22fd0ef0`), 2026-12-03T20:58Z |

## Table of contents

- [What this document is, and what it is not](#what-this-document-is-and-what-it-is-not)
- [1. The next tag is `helixconstitution-v73.5` — and how that was derived](#1-the-next-tag-is-helixconstitution-v735-and-how-that-was-derived)
- [2. Gates, their exact commands, and the measured status](#2-gates-their-exact-commands-and-the-measured-status)
  - [Row 1 changed while this was being written](#row-1-changed-while-this-was-being-written)
- [3. Why the failing rows are not surprises](#3-why-the-failing-rows-are-not-surprises)
- [4. What remains, in cut order](#4-what-remains-in-cut-order)
- [Honest boundary (`§11.4.6`)](#honest-boundary-1146)
- [Amendment — 2026-12-04 01:05 UTC (state after the overnight cycle's fixes)](#amendment-2026-12-04-0105-utc-state-after-the-overnight-cycles-fixes)
- [Amendment 2 — 2026-12-04 01:20 UTC (claims audit results applied)](#amendment-2-2026-12-04-0120-utc-claims-audit-results-applied)
  - [The full-suite retest: two runs, neither green, both diagnosed](#the-full-suite-retest-two-runs-neither-green-both-diagnosed)


## What this document is, and what it is not

This is the gate checklist a human reads before cutting the next tag. Every row names the exact
command that proves the gate, and the status is **only** what that command printed on the snapshot
above. Nothing here is inferred, remembered from an earlier release, or copied from `CHANGELOG.md`:
a row that was not run says **NOT-RUN**, and a run that could not reach a verdict says so in its own
words rather than being rounded to a pass.

This document does not claim the release is ready. As of the snapshot it is **not**: four rows FAIL,
one is CANNOT-DETERMINE, and two of the most important rows (the §11.4.40 full retest and the
`§11.4.263` killpg gate) were not run.

## 1. The next tag is `helixconstitution-v73.5` — and how that was derived

There is no `VERSION` file in this repository (`ls VERSION` → `ls: cannot access 'VERSION': No such
file or directory`), so the version truth is the tag series. The evidence, quoted from the snapshot:

```text
$ git describe --tags --abbrev=0
helixconstitution-v73.4

$ git tag --list 'helixconstitution-v73*' --sort=version:refname
helixconstitution-v73  helixconstitution-v73.1  helixconstitution-v73.2
helixconstitution-v73.3  helixconstitution-v73.4

$ git tag --sort=-creatordate | head -5
helixconstitution-v73.4
helixconstitution-v73.3
helixconstitution-v73.2
helixconstitution-v73.1
helixconstitution-v73

$ git tag -l 'helixconstitution-v73.5' | wc -l
0
```

The release series uses the `§11.4.151` project prefix `helixconstitution-v` followed by a dotted
numeric group whose positions are single digits with decimal carry (`§11.4.151`/`§11.4.235(E.5)`):
`v73`, `v73.1`, `v73.2`, `v73.3`, `v73.4`. The last released member is `v73.4`, and `v73.5` does not
exist. The next logical increment is therefore **`helixconstitution-v73.5`**: the fractional position
carries `4 → 5`, exactly as `v73.3 → v73.4` did.

`helixconstitution-v73.4` is the tag object on commit `79c9c608` ("Merge pull request #30 from
HelixDevelopment/task/CON-380-release-v73.4", 2026-11-18). Its release entry records that it was cut
**PROVISIONAL** under a `§11.4.271` waiver, with the `§11.4.40` retest owed as CON-381. That debt is
still owed and rides into `v73.5` (row 4 below).

## 2. Gates, their exact commands, and the measured status

Run on the snapshot above. "Observed" quotes the line the command printed.

| # | Gate | Exact command | Status | Observed |
| --- | --- | --- | --- | --- |
| 1 | Upstream parity (`§11.4.299`) | `bash scripts/sync/verify_upstream_parity.sh --repo . --timeout 8` | **FAIL** (exit 1) | `RESULT: BEHIND-OR-DIVERGED (9 finding(s), 0 undetermined) -- exit 1` — all nine upstreams `BEHIND ... tip 369d8f129bcd511d12cdb41baae370760fcd05f6, push owed (fast-forward)` while local `main` was `22fd0ef0` |
| 2 | Constitution submodule latest (`§11.4.299(H)`) | `bash scripts/sync/verify_constitution_latest.sh --root .` | **CANNOT-DETERMINE** (exit 2) | `RESULT: CANNOT-DETERMINE (submodules/constitution not initialised) -- exit 2` — this repository *is* the constitution, so the check has no subject here; it is a consumer-side gate, not a pass |
| 3 | Full-suite manifest | `bash scripts/run_full_suite.sh --verify-manifest` | **FAIL** (exit 3) | `RESULT: MANIFEST-MISMATCH (2 problem(s); nothing was run)` — `tests/update/reads_keys.sh: excluded row needs a 'reason: <category>: <why>' note`; excluded set differs from `config/full_suite_excluded.lock` (added `tests/jev_live/lib.sh`, `tests/jev_live/run_matrix.sh`, `tests/update/reads_keys.sh`); `census: ... sh/entry=428 ... total=1125` |
| 4 | `§11.4.40` full retest | `bash scripts/run_full_suite.sh --include-heavy` | **NOT-RUN** | many hours on this host; the preparation brief forbids running it. No `PASS-FULL` exists for any commit in this range, so hardening entry class `(L6)` stays open for this candidate |
| 5 | Doc sync (`§11.4.22`, `§11.4.53`, `§11.4.60`) | `bash scripts/testing/sync_issues_docs.sh --check` | **PASS** (exit 0) | `generate_summaries: both summaries are up to date with the database` (stage 1 and 3 skipped by `--check`, which writes nothing) |
| 6 | Gate ledger / ratchet (`§11.4.227`) | `bash scripts/gates/cm_gate_ledger_ratchet.sh` | **PASS** (exit 0) | `✅ CM-GATE-LEDGER-RATCHET: PASS — every named CM-* gate is implemented-or-deferred within the checked-in monotone-decrease baseline; no uncited vanished name` |
| 7 | Zero-findings ratchet (`§11.4.261`) | `bash scripts/gates/cm_zero_findings_monotone_ratchet.sh` | **FAIL** (exit 1) | `CM-ZERO-FINDINGS-MONOTONE-RATCHET: FAIL ratchet-snapshot='docs/findings/zero_findings_ratchet.tsv' reason=RATCHET_SNAPSHOT_MISSING (§11.4.261(C) mandates a checked-in brownfield ceiling -- none found)` |
| 8 | Escape ratchet (`§11.4.238`) | `bash scripts/gates/cm_escape_ratchet.sh` | **FAIL** (exit 2) | `ESC-VERDICT	LEDGER	FAIL	ledger not readable: docs/requests/discovery_channel.jsonl` |
| 9 | Badge row (`§11.4.259`) | `bash scripts/badges/compute_badges.sh --check` | **FAIL** (exit 1) | `BADGES: MISMATCH` — computed `version-Unreleased`, `gates-203/203_paired`, `mutation__tests-208` against README `version-v73.4`, `gates-201/201_paired`, `mutation__tests-206` |
| 10 | Process-group signal safety (`§11.4.263`) | `bash scripts/gates/cm_killpg_pgid_guard.sh` | **NOT-RUN** (budget) | two attempts (170 s and 280 s) were killed by `timeout` (exit 124) after printing 32 individual `PASS — guarded process-group signal call at <path>:<line>` lines, with **no final verdict line**. It must be run to completion by a human before a tag |
| 11 | Independent review GO on the release commit (`§11.4.209`) | — | **NOT-RUN** | the release commit does not exist yet; `docs/release/README.md` cut step 7 |
| 12 | Clean tree at the tag sha (preflight of `tag_and_release.sh`) | `git status --porcelain` | **FAIL** | six modified paths at the snapshot (`CHANGELOG.md` and this file are this preparation's; `docs/scripts/guard-track-branch-label.md`, `docs/scripts/install_agent_label_defs.md`, `scripts/fastcycle/tests/test_consumer_required_helper.sh`, `scripts/fastcycle/tests/test_consumer_required_mutations.sh`, `scripts/gates/cm_agent_type_label_mutation_test.sh` are not) |

Split: **3 PASS** (rows 5, 6, and the earlier parity reading below), **4 FAIL** (rows 1, 3, 7, 8, 9 —
five counting row 12), **1 CANNOT-DETERMINE** (row 2), **2 NOT-RUN** (rows 4, 10) plus row 11.
`§11.4.135` applies to rows 7, 8 and 10: absence of a verdict blocks exactly as a FAIL does.

### Row 1 changed while this was being written

At an earlier snapshot in the same session (`main` at `1ae4c789`) the same command answered
`RESULT: every upstream carries the sha -- exit 0` with all nine upstreams `CURRENT`. The repository is
under **active concurrent development**: `HEAD` advanced five times inside one session
(`0bde982a` → `1ae4c789` → `f281d0f3` → `369d8f12` → `22fd0ef0`), and the manifest failures fell from
four to two between two runs. Treat every row here as a reading at one sha, never as an invariant, and
re-run the whole table on the exact commit that will be tagged.

## 3. Why the failing rows are not surprises

Rows 7 and 8 are the same two consumer-data gates that already failed at the `v73.4` cut and were
filed there as CON-599 ("consumer data that was never tracked"); they are still unfixed here.
Row 9's `version-Unreleased` delta is **caused by this preparation**: `compute_badges.sh` derives the
Version badge from the first `## ` heading of `CHANGELOG.md` (its own comment, line 65: *"version: the
first `## ` heading of CHANGELOG.md"*), and the new release-material entry is now that heading, which
is the correct state for a tree carrying unreleased entries. The badge row is regenerated at cut
(`docs/release/README.md` step 6: `compute_badges.sh --print`, paste, then `--check`). The `gates` and
`mutation` deltas pre-date this preparation. Row 3 is real and blocking: with
`MANIFEST-MISMATCH` the suite refuses to start at all (`exit 3, nothing runs`), so row 4 could not
produce a verdict even if it were allowed to run.

## 4. What remains, in cut order

1. Accept or fix the excluded-set change and give `tests/update/reads_keys.sh` its `reason:` note, then
   re-run row 3 until it prints `RESULT: MANIFEST-OK`.
2. Land and push everything (`§11.4.288`, `§11.4.299`), then re-run row 1 until it prints
   `every upstream carries the sha -- exit 0`.
3. Run rows 7, 8 and 10 to completion; a red row is either fixed or carried as a tracked item with the
   `§11.4.271` waiver shape, never silently skipped.
4. Create `docs/release/helixconstitution-v73.5_entry.template.md` and render the release entry
   mechanically (`derive_release_facts.sh` → `render_release_entry.py`, cut steps 3-5), because the
   counts, item lists and per-remote ref census in it must come from committed data at the cut.
5. Run `bash scripts/run_full_suite.sh --include-heavy` on the release commit (row 4) and record its
   `RESULT:` line — this is the `§11.4.40` retest, and CON-381 stays open until it passes.
6. Obtain the `§11.4.209` independent review GO for that exact commit (row 11).
7. Regenerate the badge row (row 9), then `tag_and_release.sh --dry-run` and, on exit 0, the real run.

## Honest boundary (`§11.4.6`)

Every status above is a single reading of one command at one sha; it proves that command's output and
nothing about any listed workable item's behaviour. Rows 1, 2, 5, 6, 7, 8, 9 and 12 are read-only or
write-nothing modes; no gate was "made to pass", no file outside `CHANGELOG.md` and this document was
written by this preparation, and no tag, commit or push was made. Row 10's `PASS` lines are per-call-site
evidence with no aggregate verdict, so row 10 is **not** a pass. A password or token was never read or
printed by any command here.

## Amendment — 2026-12-04 01:05 UTC (state after the overnight cycle's fixes)

The table above was measured mid-cycle, when five gates were red. Four of those were fixed in the same cycle, so
this section records the CURRENT verdicts; where the two disagree, THIS section is authoritative and the rows
above are kept as the history of what was found.

| gate | then | now | why |
| --- | --- | --- | --- |
| badge computer `--check` | FAIL MISMATCH | **PASS** (`README badge row matches the computed row`) | the duplicate tool was deleted and the row regenerated with the canonical computer |
| §11.4.299 upstream parity | exit 1, 9 × `BEHIND` | **PASS** (`RESULT: every upstream carries the sha -- exit 0`) | pushed after every landing; re-verified each time |
| zero-findings ratchet | `RATCHET_SNAPSHOT_MISSING` | **PASS** (live 1311 = ceiling 1311) | the sweep and its brownfield snapshot landed |
| escape ratchet | ledger unreadable (rc 2) | **honest SKIP** (`BASELINE SKIP operator_decision_pending`) | `docs/requests/discovery_channel.jsonl` seeded with the cycle's real escapes |
| `--verify-manifest` | 5 problems | **2 problems, one cause** | the remaining cause is the excluded-set lock, which only a rostered human may accept |
| env-read census | FAIL `uncovered=2` | **PASS** (`uncovered=0 stale=0 needle=ok`) | two reads dispositioned: one code fix, one reasoned allowlist row |
| doc-link `--check` | not measured | **PASS** (rc 0) | §11.4.44 headers added to `Issues.md` / `Fixed.md`, parser-safe and generator-preserved |
| `sync_issues_docs --check` | not measured | **PASS** (rc 0) | the stage-1 flag defect was fixed and its contract guarded |
| tracker validate | not measured | **PASS** (598 items, all invariants) | closures and new items kept in sync |

Unchanged and honestly NOT green:

| gate | state | why it cannot be closed by an agent |
| --- | --- | --- |
| §11.4.40 full-suite retest | **NOT RUN** | the suite refuses to start on the excluded-set mismatch, and the retest is hours long — `docs/qa/release-runbook.md` step 2 |
| §11.4.209 independent reviews | **OWED** | decision D20 forbids the claude-native aliases the pin requires |
| `tests/update` full scenario sweep | **UNCONFIRMED** | does not finish inside a 1 500 s bound on this loaded host |
| escape-ratchet baseline | **operator decision** | CON-629: the gate refuses to invent a gating metric (§11.4.201(8)) |

Cycle regression sweep over the tooling this cycle added — all green:
`test_update_readme_doc_links.sh` 24/0 · `test_compute_badges.sh` 52/0 · `test_doc_revision_bump.sh` 111/0 ·
`test_sync_issues_docs_flags.sh` 6/0 · `test_zero_findings_sweep.sh` 21/0 · `test_guard_agent_type_label.sh` 44/0 ·
`test_gen_agent_label_defs.sh` 105/0 · `test_install_agent_label_defs.sh` 316/0.

## Amendment 2 — 2026-12-04 01:20 UTC (claims audit results applied)

An independent claims auditor (substrate: fcm-nvidia/nemotron-3-ultra-550b, per D28) returned **NO-GO** on two
points. Both are now resolved rather than argued with:

1. **`CM-ESCAPE-RATCHET` had NO paired mutation test** — a §1.1 violation, exactly the "gate nobody has watched
   fail" bluff the anchor forbids. `scripts/gates/cm_escape_ratchet_mutation_test.sh` now exists: 4 golden-good /
   golden-FALSE cases and 5 violation-class mutations (malformed row, self-authored row, unjustified `none`,
   ratchet increase, missing ledger) plus a META-mutation that disables the self-attestation comparison and
   requires the case to stop failing. Result: **PASS=10 FAIL=0**.
2. **This table's `--verify-manifest` row was out of date** — it said "2 problems, one cause". The operator
   accepted the excluded-set lock, and after three tool-vs-test reclassifications (`meta_test_inheritance.sh`,
   `progressive/mutation_matrix.py`, `test_bulk_classify_mutate.py` — all require arguments and were wrongly
   registered as standalone tests) it now reads **`RESULT: MANIFEST-OK`**.

Also corrected from the same audit's evidence: the tracker line below says 598 items; the live count at audit
time was 600 and is 601 after filing CON-636. The count moves; the invariant `validate: OK` is what holds.

### The full-suite retest: two runs, neither green, both diagnosed

| run | tree | outcome |
| --- | --- | --- |
| 1 | `bedef1f8` | FAILED — *"identity changed during the run"*: **I committed while it ran** (my own D28 commit). Self-inflicted; the runner was right to refuse. |
| 2 | `97e7edad` | FAILED — *"identity changed during the run after test_codegraph_mcp_preflight.sh"*: something **staged `.claude/settings.local.json`** into the index. `.claude/` had zero tracked files, so it is personal agent state; it is now gitignored (§11.4.30). |

Both failures are the runner's identity guard working as designed, not product defects. What the second run did
establish, before it was stopped: 32 tests executed, 26 PASS, 6 FAIL, and the failures are now classified —
three were tools miscategorised as tests (excluded with written reasons) and three are topology-dependent
codegraph suites that demand a prepared DB/index instead of reporting `SKIP (topology_unsupported)` per §11.4.69
(filed as **CON-636**).

**Therefore: a production tag is NOT justified tonight.** The retest has not completed on a stable tree, and
§11.4.40 requires exactly that. The next attempt should be a single uninterrupted run on an untouched checkout.
