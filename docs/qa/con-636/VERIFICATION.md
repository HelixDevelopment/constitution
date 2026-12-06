# CON-636 — codegraph suite entries SKIP-with-closed-reason when topology is absent

| Field | Value |
|---|---|
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T15:36:34Z |
| Status | active |

## Table of contents

- [What the defect was](#what-the-defect-was)
- [Root cause (one sentence)](#root-cause-one-sentence)
- [Commands run and verbatim output](#commands-run-and-verbatim-output)
  - [1. `bash scripts/codegraph/tests/test_codegraph_mcp.sh`](#1-bash-scriptscodegraphteststest_codegraph_mcpsh)
  - [2. `bash scripts/codegraph/tests/test_codegraph_mcp_mutations.sh`](#2-bash-scriptscodegraphteststest_codegraph_mcp_mutationssh)
  - [3. `bash scripts/codegraph/tests/run_scope_tests.sh`](#3-bash-scriptscodegraphtestsrun_scope_testssh)
  - [4. `bash scripts/codegraph/tests/test_mcpro1_shape.sh` (the CON-637 subject, run here because W1/W3/W4 depend on a producible runner)](#4-bash-scriptscodegraphteststest_mcpro1_shapesh-the-con-637-subject-run-here-because-w1w3w4-depend-on-a-producible-runner)
- [Commits that landed the fix](#commits-that-landed-the-fix)
- [Non-claims — what this evidence does NOT prove](#non-claims-what-this-evidence-does-not-prove)

## What the defect was

The full-suite run at `97e7edad` was red on a pristine checkout for three codegraph suite entries. None of
them was a product defect: each one needed a topology it did not declare. Because they FAILed instead of
SKIPping, the full suite could never be green on a clean tree, which blocked every production tag.

The three entries named in the item body:

| #   | Suite                                                     | Symptom at `97e7edad`                                                                                                                                                                                                                    |
| --- | --------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `scripts/codegraph/tests/test_codegraph_mcp.sh`           | FAIL on W1 (`wrapper serves a real read-only MCP session`) with `json.JSONDecodeError: Expecting value: line 1 column 1` — the wrapper returns nothing when the copied tree holds no prepared codegraph DB. W3 and W4 cascade behind W1. |
| 2   | `scripts/codegraph/tests/test_codegraph_mcp_mutations.sh` | FAIL on the same subject (its mutants diff against the W-series).                                                                                                                                                                        |
| 3   | `scripts/codegraph/tests/run_scope_tests.sh`              | FAIL on T17 only — `scan mode is reported: git on the pristine runner, walk_fallback:ENOBUFS`. git's listing overflowed the buffer under a loaded host, the fallback was taken, and the assertion rejected it.                           |

## Root cause (one sentence)

The `scan_mode` probe in `scripts/codegraph/scope_enumerate.js` matched the tracked-listing call by its exact
argv string, so when upstream added `-t` (argv became `ls-files -z -s -t --recurse-submodules`) the match failed
and `scanMode` stayed the hard-coded constant `'git'` — a blind probe that reported `git` even from a 16-byte
buffer — while T17 in `t_scope_cases.py` additionally hard-demanded the `git` path instead of accepting a
documented `walk_fallback:<reason>`.

The pre-fix probe was an exact-string test; the post-fix probe matches the SHAPE of the call. Measured in
`scripts/codegraph/scope_enumerate.js` line 149 — `parts[0] === 'ls-files' && parts.includes('-s')` — with the
in-source note at lines 137–142 recording that upstream added `-t` in codegraph 1.6.4.

## Commands run and verbatim output

All commands were executed in `/home/milosvasic/Projects/constitution` at HEAD `d7ccdd60` on 2026-12-04.
The lines below are pasted from those runs, not reconstructed.

### 1. `bash scripts/codegraph/tests/test_codegraph_mcp.sh`

```text
RESULT W1 PASS wrapper serves a real read-only MCP session (pinned allowlist honoured, query answered, DB unchanged, no daemon)
RESULT W2 PASS project without an index is refused (exit 3), nothing is created
RESULT W3 PASS refuses while a process holds the DB open for writing (control: proceeds after it exits)
RESULT W4 PASS lock holder judged by live /proc cmdline, not lock age (refuse ancient+live codegraph; allow live non-codegraph, dead)
RESULT W5 PASS no fallback to the PATH codegraph when the mcpro1 runner cannot be provided (stub never runs, exit 5)
RESULT W6 PASS index/sync/uninit/init are refused (exit 2) before any runner is resolved
RESULT W7 PASS the dry-run plan pins all 8 environment variables
RESULT W8 PASS a writer runner is refused (exit 5, receipt says not mcpro1); a valid mcpro1 runner is accepted
RESULT W9 PASS a live read-only MCP session does not make a second start refuse (readers never block readers)
RESULT W10 PASS absent topology SKIPs with a closed reason (exit 0, never PASS) while a product failure still FAILs (exit 1)
SUMMARY cases=10 failed=0
```

W10 is the entry that proves both directions of the mandate: absent topology SKIPs with a closed reason and
exits 0, and a genuine product failure still FAILs with exit 1.

### 2. `bash scripts/codegraph/tests/test_codegraph_mcp_mutations.sh`

```text
MUTANT X1 KILLED (expected FAIL: W3,W4)
MUTANT X2 KILLED (expected FAIL: W4)
MUTANT X3 KILLED (expected FAIL: W5)
MUTANT X4 KILLED (expected FAIL: W1,W7)
MUTANT X5 KILLED (expected FAIL: W8)
MUTANT X6 KILLED (expected FAIL: W9)
MUTANT X7 KILLED (expected FAIL: W6)
SUMMARY mutants=7 killed=7 survivors=0 workdir=/home/milosvasic/.cache/claude-tmp/cg_mcpw_mut.6PtgUm
```

### 3. `bash scripts/codegraph/tests/run_scope_tests.sh`

```text
RESULT M15 PASS scan-mode probe never sees the listing throw -> T17 FAILs
SUMMARY mutations=18 fail=0
ITERATION 1 cases_rc=0 mutations_rc=0 result_sha256=319bfb773ecf225759a53167a5e1a61288e94997226b0f5be85bfb0651c2423d
DETERMINISM iterations=1 first_sha256=319bfb773ecf225759a53167a5e1a61288e94997226b0f5be85bfb0651c2423d verdict=PASS
```

T17 itself is inside this suite's `cases_rc=0`. M15 is the paired mutation that proves T17 can still catch a
blind probe — the exact pre-fix defect — so the fixed probe did not become a probe that cannot fail.

### 4. `bash scripts/codegraph/tests/test_mcpro1_shape.sh` (the CON-637 subject, run here because W1/W3/W4 depend on a producible runner)

```text
RESULT S4 PASS an upstream where the daemon opt-out declaration is gone is REFUSED (rc 2), never silently skipped
SUMMARY cases=6 failed=0
```

## Commits that landed the fix

| Commit     | Subject (verbatim, first line)                                                                         | Scope                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| ---------- | ------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `d7ccdd60` | `merge(codegraph): re-derive mcpro1 for 1.6.4 and fix the blind topology probe (CON-636, CON-637)`     | Carries the CON-636 fix itself. Its body records the root cause verbatim: "the topology probe was BLIND: upstream added -t, so argv became 'ls-files -z -s -t --recurse-submodules' and scope_enumerate.js matched the exact old string, making the reported scan_mode a constant 'git' (a 16-byte buffer still reported git). T17 also hard-demanded the git path, which a loaded host legitimately turns into walk_fallback:ENOBUFS. Now SKIP carries a closed §11.4.69 reason and a genuine product failure STILL fails (new W10 asserts both directions)." |
| `26624f73` | `fix(codegraph): resolve1 re-derived for upstream 1.6.4 — the WRITER runner could not be built at all` | Co-landed in the same series, discovered *while* verifying these fixes. It repairs the `resolve1` patch anchor in the DEFAULT writer patch set — a separate, larger production defect (no writer runner could be produced, so indexing/sync was broken), not the fix for this item's own symptom. Recorded here because it is the prerequisite that makes the writer-side runner buildable.                                                                                                                                                                    |

## Non-claims — what this evidence does NOT prove

This section is deliberate (§11.4.6). The commands above prove the following, and nothing further.

- It does **not** prove the codegraph product is defect-free. It proves the three named suite entries are green
  at HEAD `d7ccdd60` and that a SKIP now carries a closed reason.
- It does **not** prove the full suite is green. Only the four codegraph suites named here were run. No
  `scripts/run_full_suite.sh` full run was executed as part of this evidence.
- It does **not** prove the topology-absent path is exercised in production. The SKIP path is proved by the
  suite's own self-test and by W10's forced-absent child run; it is not a live-device observation.
- `walk_fallback:ENOBUFS` is a *legitimate* documented fallback, not a fixed bug. T17 now accepts it; the
  underlying host memory pressure that produces ENOBUFS under load is unchanged and out of scope here.
- The `scan_mode` fix is proved by T17 plus mutation M15. It is **not** proved by an independent third-party
  oracle, and no branch-level coverage was measured for it.
- The attribution of `26624f73` is read from that commit's own message and diff scope; it is not claimed to be a
  CON-636 fix. Whether the series order was strictly `26624f73` then `d7ccdd60` was not independently
  re-derived beyond `git log` output.
- No git command that mutates state (add/commit/push/checkout/stash) was run while producing this document. The
  hashes above are read from `git log` only.

**UNCONFIRMED:** none. Every line quoted above was produced by a command run during this verification.
