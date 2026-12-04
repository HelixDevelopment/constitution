# cm_doc_reachability_mutation_test.sh — paired §1.1 mutation test guide

**Revision:** 1
**Last modified:** 2026-12-04T19:41:00Z

## Overview

Proves `CM-DOC-REACHABILITY` is load-bearing in both directions, plus the direction usually forgotten:
the blind one. §1.1 forbids a gate that cannot fail; this test supplies the evidence that this gate can.

## Prerequisites

`bash`, `python3`, `mktemp`, the gate under test, and the reachability instrument. No network, no
external service, no ambient credentials.

## Usage examples

```bash
bash scripts/gates/cm_doc_reachability_mutation_test.sh
```

Prints one `ok` / `NOT ok` line per assertion, then `RESULT: PASS n passed, m failed`. Exit `0` when all
assertions pass, `1` otherwise. Runtime is under two seconds (measured 1558–1738 ms across three runs),
which is why its manifest row is tier `default` with a recorded `override:` note rather than `heavy` —
the manifest's HEAVY_NAME heuristic matches `mutation_test`, but the unit is not heavy.

## Edge cases

Each case mutates exactly one condition in a throwaway fixture built under `mktemp -d`:

| Case | Mutation | Required verdict |
|---|---|---|
| G0 | the real repository, unmodified | PASS — proves the gate is not always-fail |
| M1 | an unreferenced document is planted | FAIL |
| M2 | that document is removed | PASS |
| M3 | the corpus is emptied | BLIND (exit 2), never PASS |
| M4 | the start document is deleted | BLIND (exit 2), never PASS |
| M5 | the **gate itself** is mutated to always-pass | returns 0 where M1 requires 1 |
| M5b | the real gate on the same corpus | still FAILs — the pair discriminates |

M3 and M4 are the §11.4.201(6) FALSE-NULL guards. M5 is the one that matters most: it mutates the gate
under test rather than its input, which is the difference between testing the instrument and testing the
mechanism.

## Internal behaviour

The fixture copies the real instrument into a temporary pseudo-project (`scripts/testing/`, `README.md`,
`docs/a.md`) so the fixture exercises the production code path, not a stub. Cleanup runs through an EXIT
trap and removes only the `mktemp` directory; the real corpus is only ever read, never written.

If M5 cannot construct its mutation — because the gate's FAIL-branch text changed — the test reports
`NOT ok` rather than silently skipping. A mutation test that quietly stops mutating is the decoration
§1.1 exists to forbid.

## Related scripts

- `scripts/gates/cm_doc_reachability.sh` — the gate under test.
- `docs/scripts/cm_doc_reachability.md` — its guide.
- `scripts/gates/cm_escape_ratchet_mutation_test.sh` — a sibling paired test for another ratchet gate.

## Last verified

2026-12-04 — `RESULT: PASS 7 passed, 0 failed` on this repository.
