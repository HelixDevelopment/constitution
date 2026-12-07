# covenant_propagation_superspec_exclusion_test.sh — the third-party fixture must be excluded, and the gate must still see real carriers

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T01:18:43Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [How §1.1 proves it is not decoration](#how-11-proves-it-is-not-decoration)
- [Control-needle aspect (§11.4.201(7)(b))](#control-needle-aspect-1142017b)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

A §11.4.307-class topology test for the propagation family. It runs the real
`cm_covenant_114_287_propagation.sh` wrapper against the real repo and requires
three things at once:

(a) the hub's third-party `submodules/superspec/examples/static-landing-page/CLAUDE.md`
    fixture is **not** reported MISSING (it is not an authored governance carrier);
(b) the superspec exclusion is reported as **applied**
    (`EXCLUDED  */submodules/superspec/examples/*`);
(c) a **control needle** — a genuine own-org carrier
    (`submodules/claude_toolkit/CLAUDE.md`) is still enumerated by the gate.

It ASSERTS: **the exclusion narrows the search honestly rather than blinding it.**

## Prerequisites

- The real repo tree, including `submodules/superspec` and `submodules/claude_toolkit`
  checked out. Without either, assertion (a) cannot be *proven*, and the script
  says so.
- `bash`, `grep`, `awk`.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_superspec_exclusion_test.sh
echo "rc=$?"
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all executed assertions passed **and** the submodule checkouts were present |
| `1` | an assertion failed |
| `2` | environment error (`mktemp`, `cd`) |
| `77` | SKIP — a required submodule checkout is absent, so assertion (a) is unprovable; the last line carries `reason=topology_unsupported` |

**This is the one place in the repository that uses `77` for SKIP.** A caller
that maps only `0/1/2` will see `77` as an unknown status. Treat it as SKIP, and
only after reading the `reason=` on the last line — the `77` is meaningless
without it.

## What a FAIL means, and the top three causes

1. **The fixture appears as MISSING.** The exclusion TSV row was lost or the glob
   changed. Fix the row in the checked-in exclusions file and keep its
   justification.
2. **The exclusion is no longer reported.** Silent narrowing is the defect this
   guards: every applied exclusion must be printed. Fix the reporting, not the
   assertion.
3. **The control needle fails.** The gate no longer enumerates
   `submodules/claude_toolkit/CLAUDE.md`, which means path (a)'s zero was vacuous
   all along. **This is the important one**: without the needle, "the fixture is
   not MISSING" is satisfied by a gate that sees nothing.

## How §1.1 proves it is not decoration

Delete the superspec exclusion row and re-run: assertion (b) must fail. Then
remove a real carrier's block: the needle assertion must fail. A version of this
test that still exits 0 in either case is testing nothing.

## Control-needle aspect (§11.4.201(7)(b))

This script *is* the needle for its sibling exclusion test. Both exceptions are
handled explicitly: an absent checkout yields `77` with a reason — never a PASS
on a vacuous zero. That rule came from review finding F7 and is the pattern to
copy: **a zero is evidence only when the needle that proves the instrument can
see has also run.**

## Internal behaviour

Creates a `mktemp` work dir, `cd`s into it (so the repo's own cwd cannot influence
the run), invokes the wrapper with an explicit `--root`, greps the captured output
for the three signatures, then evaluates the optional control needle and decides
between `0`, `1` and `77`.

## Related scripts

- `covenant_propagation_superspec_exclusion_topology_test.sh` — the scratch-clone
  variant that enforces the `77` contract.
- `covenant_propagation_third_party_hub_exclusion_test.sh` — the same discipline
  for `open_design` and `verification`, which instead SKIPs at exit 0.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_superspec_exclusion_test.sh`, 34 lines).
