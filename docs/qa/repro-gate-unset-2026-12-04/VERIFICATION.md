# Verification evidence — the six Bug items closed with reproduction_state UNSET

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:41:25Z |
| Status | active |
| Items | CON-023, CON-255, CON-257, CON-631, CON-636, CON-637 |
| Tree | worktree off `main` at `7b259dd3` |
| Method | enumerate the gap, then per item decide from evidence that EXISTS (never invent) |

## Table of contents

- [The gap, enumerated rather than trusted](#the-gap-enumerated-rather-than-trusted)
- [Items WITH captured evidence — state recorded, closure kept](#items-with-captured-evidence-state-recorded-closure-kept)
  - [CON-023 — `test_gate_env_overrides_guarded.sh` reported 116 passed / 1 failed](#con-023-test_gate_env_overrides_guardedsh-reported-116-passed-1-failed)
  - [CON-631 — env-read census still red for two gates](#con-631-env-read-census-still-red-for-two-gates)
  - [CON-636 — three codegraph suite entries FAIL on a pristine checkout](#con-636-three-codegraph-suite-entries-fail-on-a-pristine-checkout)
  - [CON-637 — mcpro1 runner receipt stale after upstream reshape](#con-637-mcpro1-runner-receipt-stale-after-upstream-reshape)
- [Items WITHOUT evidence — demoted](#items-without-evidence-demoted)
  - [CON-255 — `fc_timer_run` keeps an ignored INT/QUIT only for the `SIGINT` spelling (review R2-F1)](#con-255-fc_timer_run-keeps-an-ignored-intquit-only-for-the-sigint-spelling-review-r2-f1)
  - [CON-257 — review_record suites print NOTE SKIPPED and exit 0, read as PASS (review R2-F3)](#con-257-review_record-suites-print-note-skipped-and-exit-0-read-as-pass-review-r2-f3)
- [Honest limits — what this document does NOT prove](#honest-limits-what-this-document-does-not-prove)


## The gap, enumerated rather than trusted

An independent audit reported six Bug items closed as fixed with `reproduction_state = UNSET`. Re-derived here
(§11.4.6 — the list was not taken on trust):

```text
$ sqlite3 docs/workable_items.db \
  "SELECT atm_id,type,status,reproduction_state,investigation_state FROM items
   WHERE status LIKE '%Fixed.md%' AND reproduction_state='UNSET'"
Bug   CON-023 Fixed (→ Fixed.md) UNSET UNSET
Bug   CON-255 Fixed (→ Fixed.md) UNSET UNSET
Bug   CON-257 Fixed (→ Fixed.md) UNSET UNSET
Bug   CON-631 Fixed (→ Fixed.md) UNSET UNSET
Bug   CON-636 Fixed (→ Fixed.md) UNSET UNSET
Bug   CON-637 Fixed (→ Fixed.md) UNSET UNSET
```

Plus 3 Feature and 16 Task rows, all `UNSET`. Those are **not** violations: §11.4.294(E) scopes the two state
fields to a defect ("every other item keeps `UNSET`"), and the engine's own closure gate agrees — `states.go`
`closureReproProblems` line 850+ scopes C2 to `it.Type == "Bug"` and C3 to `it.Type == "Bug" || repro != UNSET`.
Demoting 19 non-defect rows would have been an over-correction, so they were left alone.

`validate` passed **before** any change — the gate is armed (`meta.repro_gate_armed_at = 2026-12-04T16:16:36Z`)
but all six sit in `repro_gate_exemptions` frozen at that same instant. That is the engine's deliberate
grandfathering of work closed before the gate existed; the exemption is why the defect was invisible to
`validate`, and it is the gap this document closes item by item.

## Items WITH captured evidence — state recorded, closure kept

Each was re-observed on this tree, not merely read out of an old log. All four defects live on the **host** (shell
suites and gates), so their surface is `host-only` and the honest class is `reproduced-host-fixture` (§11.4.292(B)
allows it only on a host-only surface).

### CON-023 — `test_gate_env_overrides_guarded.sh` reported 116 passed / 1 failed

RED (recorded in the item itself): `== 116 passed, 1 failed ==`. GREEN, re-run now:

```text
$ bash tests/gates/test_gate_env_overrides_guarded.sh
PASS cm_gate_env_set with --trusted as the last argument returns promptly with the default (no infinite loop)
== 117 passed, 0 failed ==
rc=0
```

One MORE check than before, so the failing case was fixed rather than deleted. Evidence:
`docs/qa/ready-for-testing-2026-12-03/VERIFICATION.md` (which also records the honest limit: a single run, and
§11.4.40 re-runs it).

### CON-631 — env-read census still red for two gates

RED then GREEN, both captured verbatim in `docs/qa/env-read-census-2026-12-03/VERIFICATION.md` (`uncovered=2`
FAIL -> `uncovered=0` PASS). Re-run now:

```text
$ bash scripts/gates/cm_gate_env_reads_allowlisted.sh
VERDICT: PASS CM-GATE-ENV-READS-ALLOWLISTED: gates=208 reads=181 guarded=56 allowlisted=125 uncovered=0 stale=0 needle=ok
```

`needle=ok` matters: the census's own control needle is present, so the zero is a measurement and not a blind
instrument (§11.4.201(7)(b), §11.4.273). Root cause: two remaining uncovered reads, dispositioned differently —
one code fix onto `cm_gate_env_set`, one allowlist row with a written reason.

### CON-636 — three codegraph suite entries FAIL on a pristine checkout

RED: the full suite at `97e7edad` failed on `test_codegraph_mcp.sh` W1 (`json.JSONDecodeError`) and on
`run_scope_tests.sh` T17 (`walk_fallback:ENOBUFS`). GREEN, re-run now:

```text
$ bash scripts/codegraph/tests/run_scope_tests.sh
RESULT T17 PASS scan mode is reported and MEASURED: ... walk_fallback:<ENOBUFS|ENOMEM> when the listing cannot fit the buffer, git when it can
SUMMARY cases=17 fail=0
RESULT M15 PASS scan-mode probe never sees the listing throw -> T17 FAILs
SUMMARY mutations=18 fail=0
ITERATION 1 cases_rc=0 mutations_rc=0 result_sha256=319bfb773ecf225759a53167a5e1a61288e94997226b0f5be85bfb0651c2423d
DETERMINISM iterations=1 first_sha256=319bfb773ecf225759a53167a5e1a61288e94997226b0f5be85bfb0651c2423d verdict=PASS
```

The `result_sha256` is **byte-identical** to the value recorded in `docs/qa/con-636/VERIFICATION.md` on
2026-12-04 — the same tree state, reproduced. M15 re-arms the pre-fix blind probe and T17 catches it, so the
fixed probe did not become a probe that cannot fail. Root cause: `scope_enumerate.js` matched the tracked-listing
argv by exact string, so upstream adding `-t` left `scanMode` a hard-coded `'git'`.

### CON-637 — mcpro1 runner receipt stale after upstream reshape

RED, captured verbatim: `{"status":"REFUSED","reason":"mcpro1: anchor 'daemonOptOutSet -> always direct' occurs
0x in lib/dist/mcp/index.js (expected exactly 1) - upstream shape changed, re-derive the patch"}`. GREEN, re-run
now:

```text
$ bash scripts/codegraph/tests/test_mcpro1_shape.sh
RESULT S1 PASS mcpro1 builds against the installed upstream (receipt names the -mcpro1 runner and the detected shape)
RESULT S4 PASS an upstream where the daemon opt-out declaration is gone is REFUSED (rc 2), never silently skipped
RESULT S6 PASS removing a single read-only guarantee from the patch module makes S2 FAIL (paired §1.1, 2 mutants)
SUMMARY cases=6 failed=0
```

S4 is the fail-closed guard kept alive after the fix and S6 is the paired mutation proving S2 can fail. Root cause:
upstream 1.6.4 relocated `daemonOptOutSet()` from `mcp/index.js` into `mcp/daemon-paths.js`, so the shape-B anchor
matched 0x and the builder correctly refused — the guard MOVED, it was not fixed; the fix adds a shape C and
forces read-only at the `MCPEngine` constructor.

## Items WITHOUT evidence — demoted

### CON-255 — `fc_timer_run` keeps an ignored INT/QUIT only for the `SIGINT` spelling (review R2-F1)

No `docs/qa/con-255/`, no verification artefact, no git commit naming the item. The fix does appear to be
present (`scripts/fastcycle/timing/fc_timer.sh` lines 789-799 now accept BOTH spellings —
`"trap -- '' SIGINT"|"trap -- '' INT"` — with an in-source note citing R2-F1), but **no captured RED exists**:
nobody recorded the pre-fix failing run, and I will not manufacture one retroactively. Implemented-and-unverified
is PROVISIONAL-DONE at best (§11.4.294(D)), never VERIFIED. Demoted to `Reopened` so it is re-verified.

### CON-257 — review_record suites print NOTE SKIPPED and exit 0, read as PASS (review R2-F3)

No `docs/qa/con-257/`, no verification artefact, no git commit naming the item, and no in-source record of the fix
comparable to CON-255's. Nothing supports the closure. Demoted to `Reopened`.

## Honest limits — what this document does NOT prove

- It does **not** prove the four re-verified items' products are defect-free. It proves each named command
  produces its GREEN on this tree and, via a paired mutation, that the check would still catch its own defect.
- The four are `host-only` surfaces. None of them is a live-device observation, so none is recorded as
  `reproduced-live`.
- CON-255 and CON-257 are demoted, **not** proven broken. Their demotion says "the closure was unsupported",
  which is all the evidence supports.
- The nineteen Feature/Task rows still carrying `UNSET` are out of §11.4.294's defect scope, not outstanding debt
  of this audit.
- No reproduction record here was back-dated: `states` were written with the current timestamp and
  `--states-updated-by AI`.
