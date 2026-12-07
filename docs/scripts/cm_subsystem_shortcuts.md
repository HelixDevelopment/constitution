# cm_subsystem_shortcuts.sh — the action-prefix SUB-SYSTEM tier is present, wired and functionally real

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

Asserts five invariants over the §11.4.140 action-prefix sub-system tier (the
grammar that lets `HELIXQA :: run the bank` or `/CONTAINERS rebuild the pod`
resolve to a *sub-system*, not just an *action*):

1. **PRESENCE** — the library defines `apx_lookup_subsystem`, `apx__py_subsystem`
   and `apx__project_root`; the registry carries a non-empty `subsystems:` block.
2. **WIRING** — `apx_expand_prompt` actually calls `apx_lookup_subsystem`, so the
   sub-system tier is reachable between the action tier and the ASK tier.
3. **GRAMMAR-HONOUR** — every declared `aliases:` token is `[A-Z][A-Z0-9_]*`; a
   lowercase-declared alias is a mis-registration that could never match, and a
   lowercase *prompt* must not expand.
4. **FUNCTIONAL** (the anti-bluff invariant) — the library is **sourced and run**
   against a controlled temp fixture project root: a named catalogue token
   resolves `verdict=expand kind=subsystem`; a token discovered from the fixture's
   `.gitmodules` also resolves `kind=subsystem`; a registered behavioural ACTION
   still resolves `kind=action` (precedence preserved); an unknown
   grammar-shaped token still ASKs; a lowercase token does not expand.
5. **PARSEABILITY** (§11.4.67) — the library and this gate parse clean under
   `bash -n`.

Invariant 4 is the point of the gate: a grep-only presence check would pass while
the tier was unreachable at run time.

## Prerequisites

- The action-prefix library and its `actions/registry.yaml` present.
- `bash`; the functional check builds its own `mktemp` fixture project root.

## Usage examples

```bash
bash scripts/gates/cm_subsystem_shortcuts.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | PASS — all five invariants hold |
| `1` | FAIL — at least one invariant violated (violations printed) |
| `2` | environment error — library or registry not found, or an unknown argument |
| `3` | (internal only) emitted inside the fixture subshell when the library fails to source; not a documented verdict code of the gate |

## What a FAIL means, and the top three causes

1. **Wiring lost.** `apx_expand_prompt` no longer calls `apx_lookup_subsystem`,
   so sub-system tokens degrade to ASK. Fix the call site, not the gate.
2. **Grammar violated.** An alias was declared lowercase (or mixed case) and can
   never match the uppercase grammar — or the runtime now expands a lowercase
   prompt, which §11.4.140 forbids. Fix the registry, or the resolver's
   case-handling.
3. **Precedence broken.** A registered behavioural ACTION now resolves
   `kind=subsystem`, or an unknown grammar-shaped token stops asking. Both change
   user-visible resolution semantics, so both are FAILs even though nothing
   crashes.

## How §1.1 proves it is not decoration

The paired mutation test removes the `apx_lookup_subsystem` call from
`apx_expand_prompt` (invariant 2 must FAIL) and separately makes a lowercase
prompt expand (invariant 3/4 must FAIL). Because invariant 4 executes the real
library against a fixture, a mutation that only deletes the *string*
`apx_lookup_subsystem` from a comment cannot satisfy the gate.

## Control-needle aspect (§11.4.201(7)(b))

Invariants 1–3 are text scans; invariant 4 is the needle that proves the scans
describe something real. If you ever see 1–3 PASS while 4 FAILs with "library
did not define the helper", the text scan is matching prose and the earlier
PASSes are worthless. Run with the fixture left in place to inspect it if the
functional block misbehaves.

## Internal behaviour

Checks presence in source, then verifies the call graph in `apx_expand_prompt`,
then validates alias casing across the registry, then sources the library inside
a subshell with a fixture root (including a synthetic `.gitmodules`) and asserts
the five runtime outcomes. Finally `bash -n`s both files.

## Related scripts

- `docs/scripts/action_prefix_lib.md` — the library under test.
- `cm_bridge_layer_presence.sh` — sibling presence+wiring gate for the bridge tier.

## Last verified date

2026-12-04 (read against `scripts/gates/cm_subsystem_shortcuts.sh`, 217 lines).
