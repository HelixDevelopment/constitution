# covenant_propagation_third_party_hub_exclusion_test.sh — third-party reference checkouts are not governance carriers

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

Asserts that the two third-party reference checkouts in this hub — the pinned
OpenDesign checkout (`submodules/open_design`, nexu-io/open-design, §11.4.162) and
`submodules/verification` (ArcBlock/agent-skills) — are excluded from the
propagation family, because their `AGENTS.md` / `CLAUDE.md` files are
**upstream-authored**, not ours.

It ASSERTS five things:

(a) no carrier under `submodules/open_design/` is reported MISSING;
(b) no carrier under `submodules/verification/` is reported MISSING;
(c) the `open_design` exclusion is reported applied;
(d) the `verification` exclusion is reported applied;
(e) control needle: the gate still audits the hub's own `CLAUDE.md` (`PRESENT CLAUDE.md`).

## Prerequisites

- `submodules/open_design/AGENTS.md` present **and** `submodules/verification/`
  present, for the assertions to mean anything.
- `bash`, `grep`, `awk`.

## Usage examples

```bash
bash scripts/gates/covenant_propagation_third_party_hub_exclusion_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | all assertions passed — **or** SKIP: the two submodules are not checked out, so there is nothing to exclude |
| `1` | an assertion failed |
| `2` | environment error (`mktemp`, `cd`) |

**Note the SKIP convention here: exit 0, with the word `SKIP` in the text.** This
differs from `covenant_propagation_superspec_exclusion_test.sh`, which SKIPs with
`77` plus `reason=topology_unsupported`. Both are in the same family; do not
assume one from the other. An exit-0 SKIP is a real hazard for a caller that maps
`0` to PASS — read the output, and prefer a runner that asserts on the text.

## What a FAIL means, and the top three causes

1. **A third-party carrier is reported MISSING.** The exclusion row was lost or
   the glob changed. This would make the gate demand a block inside upstream code
   we do not own — a §11.4.28 violation dressed as compliance.
2. **An exclusion is no longer reported applied.** Silent narrowing; same fix as
   above, and keep the per-row justification in the checked-in exclusions TSV.
3. **The control needle fails** (`PRESENT CLAUDE.md` absent). The gate no longer
   audits our own carrier, which makes (a) and (b) vacuous.

## How §1.1 proves it is not decoration

Remove one of the two exclusion rows and re-run: (c) or (d) must fail. Then
delete a block from the hub's own `CLAUDE.md`: the needle must fail. An
assertion-set that stays green through both is decoration.

## Control-needle aspect (§11.4.201(7)(b))

Assertion (e) is the needle: a zero for "no third-party carrier MISSING" is only
evidence if the same run demonstrably saw a carrier it *should* see. That is why
the run invokes the real `cm_covenant_114_270_propagation.sh` wrapper rather than
a stub.

## Internal behaviour

Exits early with the SKIP line when either checkout is absent; otherwise makes a
`mktemp` dir, `cd`s there, runs the wrapper with an explicit `--root`, and greps
the captured output for the five signatures. Prints `# pass=N fail=M` and returns
`[ "$F" -eq 0 ]`, so a single failed assertion is `1`.

## Related scripts

- `covenant_propagation_superspec_exclusion_test.sh` — sibling exclusion test
  (`77` SKIP convention).
- `covenant_propagation_superspec_exclusion_topology_test.sh` — the topology
  contract for the `77` path.

## Last verified date

2026-12-04 (read against `scripts/gates/covenant_propagation_third_party_hub_exclusion_test.sh`, 24 lines).
