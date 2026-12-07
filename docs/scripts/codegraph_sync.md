# codegraph_sync.sh — RETIRED (script deleted 2026-12-05, CON-654)

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T00:45:15Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Why it was deleted](#why-it-was-deleted)
- [Where the mechanism went](#where-the-mechanism-went)
- [How the regression is prevented](#how-the-regression-is-prevented)
- [Manual / operator note](#manual-operator-note)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
**The script no longer exists.** `scripts/codegraph_sync.sh` was **deleted** on 2026-12-05 because it was a
**second writer** of the CodeGraph index beside the sanctioned single writer
`scripts/codegraph/codegraph_safe.sh`. This page remains only so a reader who finds an old reference learns
where the mechanism went; it documents no runnable script.

## Why it was deleted
The defect was already recorded on this very page (revision 1, "Documentation defect found"): the script
invoked stock `codegraph sync .` — directly or via `npx -y @colbymchenry/codegraph` — with **no writer lock,
no patched runner, no watchdog and no scope guard**, while §11.4.78(7) and §11.4.80(5) require every
`init`/`index`/`sync` to go through `codegraph_safe.sh`.

Two properties made it survive review, and both are now closed mechanically:

1. **The write subcommand was reached through a variable.** The invocation is `${CG} sync .`, where `CG` is
   either `codegraph` or the npx form. `CM-CODEGRAPH-SAFE-INDEX-PATH` (`codegraph_guard.sh`) matches a
   *literal* `codegraph init|index`, so the indirect shape was never seen. A literal-only scanner is a
   substring match, and a substring match cannot see structure (§11.4.201(7)).
2. **Two implementations of one mechanism.** `codegraph_update_and_resync.sh` had already been fixed (review
   2026-11-04 F-CG1, commit `00d4d50`) to route `init`/`sync` through `codegraph_safe.sh`; this script kept the
   pre-fix pattern, so the tree carried the mechanism twice with one copy unsafe (§11.4.251).

Deleting it is a §11.4.122 removal with a superseding implementation, not a capability loss: every job it did
is covered by the sanctioned path, and its evidence-ledger append is available from
`codegraph_update_and_resync.sh` and `codegraph_safe.sh`.

## Where the mechanism went
| Old job of `codegraph_sync.sh` | Now |
| --- | --- |
| `init` / `sync` one project's index | `scripts/codegraph/codegraph_safe.sh` (the ONE writer) |
| update the tool, then resync, then validate | `scripts/codegraph_update_and_resync.sh` (routes through the writer) |
| refuse while another indexer runs | `codegraph_safe.sh`'s writer slot (a live writer is refused, not raced) |
| append the outcome to `docs/codegraph/Status.md` | `codegraph_safe.sh` / `codegraph_update_and_resync.sh` |
| read-only MCP access to the index | `scripts/codegraph/codegraph_mcp.sh` (never writes) |

## How the regression is prevented
* `CM-CODEGRAPH-SINGLE-WRITER` + `CM-CODEGRAPH-MCP-REGISTRATION-READONLY` —
  `scripts/gates/cm_codegraph_single_writer.sh`. It censuses **every shape** of a write invocation (literal,
  npx, **indirect `${CG} sync`**, python argv list) and asserts the closed set of writers contains exactly
  `codegraph_safe.sh`; it also fails if any MCP registration reverts to a stock `serve --mcp`.
* Paired §1.1 mutation `scripts/gates/cm_codegraph_single_writer_mutation_test.sh` — the
  `CW-A2-INDIRECT-SECOND-WRITER` case reproduces this exact shape as a mutant and requires the gate to FAIL,
  so the blind spot that let this script live cannot come back unnoticed.
* `scripts/codegraph/tests/test_mcp_serve_readonly_argv.sh` — the read-only MCP route's `--no-watch` argv
  invariant.

## Manual / operator note
Nothing to run. If an older guide or script tells you to run `codegraph_sync.sh`, run
`scripts/codegraph_update_and_resync.sh` (or `codegraph_safe.sh sync`) instead, and treat the reference as
stale documentation to be corrected.

## Related scripts
* `scripts/codegraph/codegraph_safe.sh` — the ONLY sanctioned CodeGraph writer.
* `scripts/codegraph_update_and_resync.sh` — update + resync + validate, through the writer.
* `scripts/gates/cm_codegraph_single_writer.sh` — the gate that keeps the set closed.

## Last verified date
2026-12-05 — the script's absence is asserted by `scripts/gates/cm_codegraph_single_writer.sh`
(`writers_observed=1`, PASS) and its reintroduction is a killed mutant in the paired mutation test.
