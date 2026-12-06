# CON-637 — mcpro1 read-only runner re-derived for codegraph upstream 1.6.4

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
  - [1. `bash scripts/codegraph/tests/test_mcpro1_shape.sh`](#1-bash-scriptscodegraphteststest_mcpro1_shapesh)
  - [2. `bash scripts/codegraph/tests/test_codegraph_mcp.sh`](#2-bash-scriptscodegraphteststest_codegraph_mcpsh)
  - [3. `bash scripts/codegraph/tests/test_codegraph_mcp_mutations.sh`](#3-bash-scriptscodegraphteststest_codegraph_mcp_mutationssh)
  - [4. `python3 scripts/codegraph/fk_index_patch.py --dst /tmp/x`](#4-python3-scriptscodegraphfk_index_patchpy---dst-tmpx)
- [Commits that landed the fix](#commits-that-landed-the-fix)
- [Non-claims — what this evidence does NOT prove](#non-claims-what-this-evidence-does-not-prove)

## What the defect was

Reproduced 2026-12-04 on `main`: the vendored codegraph upstream changed shape, so the `mcpro1` patch receipt
no longer matched and the read-only runner could not be produced at all. `test_codegraph_mcp.sh` failed on W1
with:

```text
codegraph_mcp: cannot provide the read-only runner (no fallback to the PATH codegraph):
{"status": "REFUSED", "reason": "mcpro1: anchor 'daemonOptOutSet -> always direct' occurs 0x in
lib/dist/mcp/index.js (expected exactly 1) - upstream shape changed, re-derive the patch"}
```

Two behaviours must be kept distinct, and were:

- The **fail-closed** behaviour was already correct and is preserved: the wrapper refused rather than falling
  back to an unprotected `codegraph` from `PATH`. W5 and the MUTANT X3 pair still assert this.
- The **defect** was that the patch itself had gone stale, so no read-only runner existed to refuse *or* serve.

Consequence: every W1/W3/W4-style case failed, and both MCP mutation suites failed with them.

## Root cause (one sentence)

Upstream codegraph 1.6.4 relocated `daemonOptOutSet()` out of `mcp/index.js` into `mcp/daemon-paths.js`
(exported, and called as `(0, daemon_paths_1.daemonOptOutSet)()`) and rewrote the `MCPEngine` construction adding
an `onWorkBegins` liveness watchdog, so the shape-B anchor `function daemonOptOutSet() {` matched **0x** in
`mcp/index.js` and the builder correctly refused — the guard MOVED, it was not fixed.

The in-source record is `scripts/codegraph/runner_patches/mcpro1.py` lines 152–175 ("shape C: CodeGraph >= 1.6.4
(measured 2026-12-04 on the installed v1.6.4)"), which states the measured refusal verbatim and explains that
forcing the opt-out true at its new home also disables the hook client's daemon RPC path
(`hook-client.js`: `if (daemonOptOutSet()) return UNAVAILABLE`), which is what a read-only runner wants.

The fix adds **shape C** rather than chasing one construction literal: the opt-out is patched at its new home, and
read-only is forced at the `MCPEngine` **constructor** (`readOnly: true, watch: false, queryPool: false`) so the
whole class stays closed whatever the construction site asks for, including options a future release may add.

## Commands run and verbatim output

All commands were executed in `/home/milosvasic/Projects/constitution` at HEAD `d7ccdd60` on 2026-12-04.
The lines below are pasted from those runs, not reconstructed.

### 1. `bash scripts/codegraph/tests/test_mcpro1_shape.sh`

```text
RESULT S1 PASS mcpro1 builds against the installed upstream (receipt names the -mcpro1 runner and the detected shape)
RESULT S2 PASS the built runner carries every read-only guarantee (source shapes + daemon opt-out forced true at runtime)
RESULT S3 PASS an already-patched tree is refused (rc 2, marker guard) instead of double-patching
RESULT S4 PASS an upstream where the daemon opt-out declaration is gone is REFUSED (rc 2), never silently skipped
RESULT S5 PASS the built runner refuses 'index' (exit 78, names READ-ONLY) and answers '--version' (exit 0)
RESULT S6 PASS removing a single read-only guarantee from the patch module makes S2 FAIL (paired §1.1, 2 mutants)
SUMMARY cases=6 failed=0
```

S1 is the direct proof the receipt now matches the installed upstream and the `-mcpro1` runner is named in it.
S2 proves the read-only guarantees survive the shape change. **S4 is the pre-fix defect re-armed as a permanent
guard**: an upstream where the opt-out declaration has vanished is still REFUSED (rc 2), never silently skipped —
so the next upstream relocation cannot degrade into an unguarded runner. S6 is the paired §1.1 mutation proving
S2 can fail.

### 2. `bash scripts/codegraph/tests/test_codegraph_mcp.sh`

```text
RESULT W1 PASS wrapper serves a real read-only MCP session (pinned allowlist honoured, query answered, DB unchanged, no daemon)
RESULT W5 PASS no fallback to the PATH codegraph when the mcpro1 runner cannot be provided (stub never runs, exit 5)
RESULT W8 PASS a writer runner is refused (exit 5, receipt says not mcpro1); a valid mcpro1 runner is accepted
SUMMARY cases=10 failed=0
```

W1 is the case that was failing in the reproduction. W5 proves the fail-closed no-PATH-fallback guarantee is
intact after the fix. W8 proves the receipt correctly distinguishes a valid `mcpro1` runner from a writer runner.

### 3. `bash scripts/codegraph/tests/test_codegraph_mcp_mutations.sh`

```text
MUTANT X3 KILLED (expected FAIL: W5)
SUMMARY mutants=7 killed=7 survivors=0 workdir=/home/milosvasic/.cache/claude-tmp/cg_mcpw_mut.6PtgUm
```

X3 is the mutant that removes the no-PATH-fallback guarantee and it is killed — the fail-closed property is
load-bearing, not decorative.

### 4. `python3 scripts/codegraph/fk_index_patch.py --dst /tmp/x`

The co-landed writer-side fix (`26624f73`) is proved by the default patch set now building end to end:

```text
  "status": "CREATED",
  "runner_key": "1.6.4-fkidx1-resolve1-resolve2",
  "patched_dbjs_sha256": "eae36b3cbd04da3eba15a92fa14fe20f836f1ed6312ea6eb90539a99e98ff695",
```

Before `26624f73` this same invocation returned `{"status":"REFUSED","reason":"resolve1: anchor 'clearCaches
knownFiles/cachesWarmed reset' occurs 0x ..."}`. The `status=CREATED` above is therefore a measured change of
state, not a re-assertion.

## Commits that landed the fix

| Commit | Subject (verbatim, first line) | Scope |
|--------|-------------------------------|-------|
| `d7ccdd60` | `merge(codegraph): re-derive mcpro1 for 1.6.4 and fix the blind topology probe (CON-636, CON-637)` | Carries the CON-637 fix. Its body states: "the guard MOVED, it was not fixed. Upstream relocated daemonOptOutSet() from mcp/index.js into mcp/daemon-paths.js and rewrote the MCPEngine construction (adding onWorkBegins). So the shape-B anchor matched 0x and the builder correctly REFUSED (fail-closed, no PATH fallback — that behaviour is preserved). The fix adds a shape C that patches the opt-out at its new home and forces read-only at the MCPEngine constructor (readOnly/watch/queryPool), closing the whole class rather than one construction literal." |
| `26624f73` | `fix(codegraph): resolve1 re-derived for upstream 1.6.4 — the WRITER runner could not be built at all` | Co-landed in the same series. It repairs the `resolve1` patch anchors, four of five of which had gone stale, so the **default writer patch set** (`fkidx1,resolve1,resolve2`) builds again. This is the writer-runner counterpart — production indexing/sync, not the `mcpro1` read-only runner — and is recorded here because it is the other half of the 1.6.4 anchor migration. |

## Non-claims — what this evidence does NOT prove

This section is deliberate (§11.4.6). The commands above prove the following, and nothing further.

- It does **not** prove the read-only runner can never write. It proves the declared guarantees (allowlist, no
  daemon, no watcher, no query pool, no writer lock) are present in the built runner and that S2 catches their
  removal. A guarantee not enumerated in S2 is not covered by S2.
- It does **not** prove the codegraph product is defect-free, nor that the upstream will not relocate the anchor
  again. It proves the *present* shape is handled and that a future relocation still fails closed (S4).
- It does **not** prove `datafrag1` is fixed. `26624f73`'s own message records: "datafrag1 remains stale but is
  excluded from the default set — recorded rather than silently ignored." That remains open and is not claimed
  here.
- It does **not** prove the writer patch set is correct on a live index. The evidence is the builder reporting
  `status=CREATED` with a runner key; no live `init`/`index`/`sync` was executed against this repository's
  production index during this verification.
- The `status=CREATED` run used `--dst /tmp/x`, a throwaway destination. It proves the patch set applies to the
  installed upstream; it does not prove anything about the live index at this checkout.
- It does **not** prove the full suite is green. Only the codegraph suites named above were run.
- The attribution of `26624f73` is read from that commit's own message and diff scope.
- No git command that mutates state (add/commit/push/checkout/stash) was run while producing this document.

**UNCONFIRMED:** none. Every line quoted above was produced by a command run during this verification.
