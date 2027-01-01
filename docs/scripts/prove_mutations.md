# prove_mutations.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-04 |
| Last modified | 2026-12-24T03:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
  - [The kill criterion](#the-kill-criterion)
- [Output](#output)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
  - [The renderer variant (`render/prove_mutations.sh`)](#the-renderer-variant-renderprove_mutationssh)
- [Last verified](#last-verified)

## Overview

`prove_mutations.sh` is the **§1.1 paired-mutation proof for label-sync CORE**. It answers the question a
passing test suite cannot answer about itself: *would these tests actually catch a regression?*

The method: copy the Go module to a **scratch** directory, apply one independent mutant to each copy, run
`go test`, and **require the suite to FAIL**. A control run of the unmutated copy must pass. A mutant that
survives means the tests do not guard that behaviour — the suite is decoration for that code path.

This is the §1.1 discipline applied at the module level rather than per gate, and §11.4.107's
self-validated-oracle rule: a test suite is an instrument, and an instrument never observed failing on a
genuinely broken artifact has not been validated.

**59 mutants**, covering: the original six; the review's **surviving** mutants (seq-before-snapshot,
`TTL >=`, inheritance depth, following-ancestor leak, `started_at`, heartbeat revive, verify
fold/seq/snapshot, fsync removal); one per new mechanism (derived binding, sanitising, compaction, reaping,
pid start-time, lock timeout, owner/orphan checks, socket fallback/umask, hub ring, `--clear`); and the
second review's (bus.addr after bind, exit 3, hello limit, stale sweeper age/liveness/batch, patch-id
checks in **both** prepare and fold, pid range, explicit-alias pin on register **and** update).

The inclusion of the reviewer-found survivors is the part worth noting: those are the mutants that
previously got through, so they are exactly the ones a future regression would resemble.

## Prerequisites

- `bash`, `go`, `sed`, `cmp`, `mktemp`.
- The Go module next to this script (no inputs are read from elsewhere).
- No network: the build runs with `GOPROXY=off` because the module is stdlib-only.

## Usage examples

```bash
# run the whole proof
bash scripts/label-sync/prove_mutations.sh

# list the mutant names without running them
bash scripts/label-sync/prove_mutations.sh --list

# run a subset
bash scripts/label-sync/prove_mutations.sh --only seq-before-snapshot,fsync-removal

# verify the harness itself: one known NON-COMPILING mutant, expected exit 2
bash scripts/label-sync/prove_mutations.sh --selftest
```

`--selftest` is the control on the control: it feeds a mutant that cannot compile and requires exit `2`
(UNDETERMINED), proving the harness can tell "the suite failed" apart from "the build failed".

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every selected mutant was **KILLED** and the control run was green. |
| `1` | A mutant **SURVIVED**, or the control failed. |
| `2` | **Cannot determine** — no `go`, a copy failure, a mutation that did not apply, or **any mutant UNDETERMINED**. Never a pass. |

### The kill criterion

A mutant counts as KILLED **only** when both hold:

1. it **compiles** — `go test -run '^$' ./...` builds every test binary; **and**
2. the suite reports at least one `--- FAIL:` line.

A mutant that does not compile, or that "fails" without any `--- FAIL:` (a panic, a timeout, a `vet`
error), is **UNDETERMINED — it proves nothing** — and the proof fails. Without that rule, a mutant that
merely broke the build would be scored as a successful kill and the harness would report confidence it had
not earned (`review-2` finding 5).

## Output

One line per mutant —

```text
KILLED <name> <failing tests...>
SURVIVED <name>
UNDETERMINED <name>
NOT-APPLIED <name>
```

— followed by a summary. `KILLED` naming the failing tests is what lets a reader confirm the *right* test
caught the mutant, not merely some test.

## Edge cases

- **`go` not installed.** Exit `2` immediately (`go not found` on stderr).
- **A mutant that fails to apply.** `NOT-APPLIED`, exit `2` — a mutation that silently did not happen would
  otherwise be reported as a kill.
- **A mutant that breaks the build.** `UNDETERMINED`, exit `2` (see the kill criterion).
- **A test that panics or times out.** `UNDETERMINED`, not killed — a panic is not evidence that an
  assertion caught the change.
- **Parallelism.** `go test -p 2` under `nice`, so a full sweep does not monopolise the host (§12).
- **The real tree.** Never edited: every mutant lives in a `$TMPDIR` scratch copy, removed by a trap. A run
  killed mid-way may leave a scratch dir behind; it cannot have touched the module.
- **`--selftest`.** Expects exit `2`; any other result means the harness's own discrimination is broken.

## Internal behaviour

1. Verifies `go` exists (`2` if not); parses `--only` / `--list` / `--selftest`.
2. Copies the module into a scratch dir under `$TMPDIR` (trap-removed).
3. Runs the **control**: `go test` on the unmutated copy must pass.
4. For each selected mutant: copy, apply the mutation, confirm it applied, build the test binaries, then
   run the suite.
5. Classifies each mutant as `KILLED` / `SURVIVED` / `UNDETERMINED` / `NOT-APPLIED` using the kill
   criterion.
6. Prints one line per mutant plus a summary; exits `0` / `1` / `2` per the table.

## Related scripts

**Sibling proofs** in the same directory: `scripts/label-sync/prove_hook_mutations.sh`,
`scripts/label-sync/prove_adapter_mutations.sh`, `scripts/label-sync/render/prove_mutations.sh`,
`scripts/label-sync/mcp/prove_mcp_mutations.sh`. This one covers the **Go core**; the others cover the
hooks, adapters, renderers and MCP surface respectively.

**Shared guide slot:** the documentation convention keys a guide on the script **stem**, so this single
`prove_mutations.md` documents both `scripts/label-sync/prove_mutations.sh` (the Go core proof, described
above) and `scripts/label-sync/render/prove_mutations.sh` (the renderers' proof). Read the section below for
the renderer variant's differences.

### The renderer variant (`render/prove_mutations.sh`)

`render/prove_mutations.sh` applies the same kill criterion (compile, then require at least one `--- FAIL:`)
to the **rendering** layer — the status line, title and shell integration — rather than the Go core. Its
mutants target label rendering, sanitisation and freshness markers, so it proves the renderers would be
caught lying about what they display, which is the same failure class as the core proof but on the display
path.

`UNCONFIRMED:` the renderer variant's own mutant count, flag set and exact exit table were not read while
writing this guide; the shared kill criterion and the `0` / `1` / `2` convention are inherited from the core
proof by the house pattern, but treat the specifics as unverified until the script is read directly.

Anchors: §1.1 (mutation-paired gates), §11.4.107 (self-validated oracle), §11.4.201 (guard asserts the
real condition), §11.4.18 (documentation).

See also `docs/scripts/labelctl.md` and `docs/scripts/bincache.md` (the code under test).

## Last verified

2026-12-04 — `bash -n scripts/label-sync/prove_mutations.sh` → exit `0`. `bash
scripts/label-sync/prove_mutations.sh --list` prints the mutant names and exits `0` (listing does not run
the proof).

## Amendment 2026-12-24 (B6, PR 126)

A full run takes up to 2574 s (observed upper bound); `config/full_suite_unit_timeouts.tsv` carries a 3900 s row. Run it with TMPDIR on tmpfs `/tmp`: on a separate ext4 volume the control fails (cause not isolated). The renderer tests it drives now pin `TERM`, see `docs/scripts/test_render.md`.
