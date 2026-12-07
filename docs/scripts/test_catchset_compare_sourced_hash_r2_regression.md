# test_catchset_compare_sourced_hash_r2_regression.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

Guard for one fix to `gates/catchset_compare.py`: `combined_content_hash()` must cover a gate script's
`.`/`source`d sibling engine file, not only the gate script's own bytes. T085 US2 Round 2 item **I-R2-1**
(IMPORTANT, 2026-09-30).

The Round 2 reproduction the header records: gutting a `lib/*.sh` engine while leaving the gate script
itself byte-identical produced `old_sha256 == new_sha256` and `rc=0 / superset=true / changed=[]` *pre-fix*.
A gate whose engine was hollowed out therefore compared as **unchanged** — the strongest possible false
clean, because "nothing changed" is not even reported as a miss.

Scope is deliberately narrow: this is a **unit-level** check that imports `catchset_compare.py` directly via
`importlib`, not a `compare` subcommand invocation. The header states the reason — the existing
`test_catchset_compare_red.sh` (71/71) already proves the surrounding `compare` pipeline end-to-end, and this
one is deterministic, fast and focused exactly on the fixed mechanism.

## Prerequisites

- `sh`, `python3` (with `importlib.util`), `grep`, `chmod`, `mktemp`.
- `gates/catchset_compare.py` at `$FC/gates/catchset_compare.py`, resolved from the test file's directory.
- Two module-level helpers must be importable by name from that file: `combined_content_hash` and
  `sha256_file`. A rename makes the import block exit `1` rather than silently skipping.

## Usage examples

```bash
sh scripts/fastcycle/tests/test_catchset_compare_sourced_hash_r2_regression.sh
```

There are no flags, arguments or environment variables. The scratch corpus is a `mktemp -d` root removed by
an `EXIT INT TERM` trap.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The single check passed: `== Summary: ok 1 / NOT ok 0 ==`. |
| `1` | The check failed — either the inner Python block exited `1` (bad import, no hash change detected) or the outer `FAIL -gt 0` tail fired. |

Caller-relevant points:

- The suite contains exactly **one** check (R1). There is no partial-credit path and no way for it to report
  "skipped": a missing module name in the tool is a hard `1`, not a pass.
- Inner diagnostics go to **stdout**, captured into `$OUT` and echoed; the Python block's own `print`ed
  `FAIL:` line and the shell harness's `FAIL:` line can both appear for one failure.
- No result document is written and no C-001 code beyond `0`/`1` is used — expected for a test suite, and a
  deliberate departure from the tool-side convention that findings are `1` and blindness is `4`. Here `1`
  means "the guard did not hold", nothing finer.
- The failure branch `bad "R1: ... (rc=$RC)"` prints `rc` so a caller reading only stdout can recover the
  inner Python status that the shell collapsed away.

## Internal behaviour

- Writes `$SCRATCH/lib/engine.sh` defining `run_check() { return 0; }` and `$SCRATCH/gate_sourcing.sh`, which
  resolves its own `HERE`, sources `lib/engine.sh` and `exit $?` from `run_check`. Both are `chmod +x`'d.
- Inside Python: imports the tool, computes `combined_content_hash()` for the gate before any change, then
  **gutts** the sourced engine in place — rewriting it to `run_check() { return 1; }  # GUTTED` — leaving
  `gate_sourcing.sh` untouched, and recomputes.
- The assertion is structural, not cosmetic: it requires the combined hash to **change**, and separately
  requires plain `sha256_file()` over the gate script to stay **identical**. That second requirement is the
  **positive control** — it reproduces the pre-fix blind spot in the same run, so the test distinguishes
  "the combined hash has the extra coverage" from "some hash changed because the tree changed".
- The outer shell confirms PASS only when both the inner `rc` is `0` **and** stdout still carries the literal
  line starting `OK: plain sha256_file is blind`. A Python block that exits `0` without emitting that line
  fails the check — the marker is load-bearing, not decorative.

## Edge cases

- **A gate that sources its engine by a path the hash walker cannot resolve** is not covered here; the
  fixture sources through `$HERE/lib/engine.sh`, the shape the fix targets. Other `source` forms
  (`source` vs `.`, absolute vs relative, transitive sourcing of a sourced file) are
  `UNCONFIRMED:` — the header claims coverage of "the `.`/`source`d sibling engine file", singular.
- **Not exercised:** what happens when the sourced file is *deleted* rather than gutted, or when a sourcing
  cycle exists. No fixture builds either.
- The engine is gutted **in place** under the scratch root, so the test cannot leave the checkout modified;
  there is no "restore" step to get wrong, but equally there is no proof of behaviour on an unwritable tree.
- Because the check is unit-level, it proves the hash function and proves nothing about whether `compare`
  *uses* it correctly — that is `test_catchset_compare_red.sh`'s claim, and the header says so explicitly.

## Related scripts

- `scripts/fastcycle/gates/catchset_compare.py` — the tool under guard; `combined_content_hash()` and
  `sha256_file()` are the two helpers it pins.
- `test_catchset_compare_red.sh` — the end-to-end `compare` suite (71 checks) this file deliberately does not
  duplicate.
- `test_catchset_compare_seed_independence_r2_regression.sh` — the sibling Round 2 guard (I-R2-9) for the
  same tool: independent seed source, `seed_conflict`, and `defect_blind` on gate time-out.
- `fc_common.sh` — the shared `body_hash` accessor the catchset family uses; note it excludes `run_meta`,
  which is a different notion of "content hash" from `combined_content_hash()`'s file-tree walk.
