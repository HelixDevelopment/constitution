# test_tier_routing_red.sh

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

T109 (SpecKit-004, User Story 4 / Phase E) RED baseline for `context/tier_route.py`, per plan.md T-E06 (*"per
task class with a deterministic verifier, start at the lightest tier that fits the window … escalate one tier
on verifier failure; calibrate on recorded outcomes; reviews are hard-excluded"*) and tasks.md T109's own line.
SC-005, FR-023.

**No contract file exists for this tool.** `contracts/common-conventions.md`'s "Tool map" lists
`$FC/context/tier_route.py (T-E06)` among the tools with *"no contract in this directory … Their interface,
output and RED fixtures are fixed by the plan task text until a contract is written."* Unlike sibling RED tests
that borrowed verb forms from a real contract, **this file defines the entire interface — verb name included**.

A constitutional constraint binds the design of the test itself, not only the implementation: §11.4.231 clause
(E) is a HARD PIN — code reviews (and §11.4.211 merge-conflict resolution) must always run on Opus at `xhigh`,
never tiered down by any mechanism. `tier_route.py`'s selection logic must therefore never be allowed to route
a review-class task **at all** — reviews stay outside its scope, not merely defaulted to the top tier within
it. The golden-bad fixture `tr_bad_review_routed_cheap.json` and its discriminator
`tr_negctrl_no_verifier.json` (which likewise has no deterministic verifier but is NOT a review, so is NOT
refused) exist specifically to prove that distinction is real.

## Prerequisites

- `bash`, `python3`, and `fixtures/tier_route/` — read its README before touching this file; the tier ladder
  and the closed wire-format vocabulary the oracle uses are documented there.
- The paired mutation proof named by T111 runs against this suite.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_tier_routing_red.sh
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | All cases held (or, in the RED state, the baseline was confirmed as documented). |
| `1` | A case failed, or the tool is present and contradicts the defined interface. |
| `2` | Setup error: unusable `TMPDIR`. |
| `130` / `143` | The `INT` / `TERM` traps fired — temp dir removed, children reaped, conventional status returned. |

The suite ends with `exit $fail` (0 or 1) and prints one of two banners: `=== T109 RED BASELINE CONFIRMED` when
the tool is absent, or the GREEN banner once `context/tier_route.py` has landed and every fixture check passed
against the real tool. **Both banners accompany exit `0`** — the banner text, not the status, distinguishes RED
from GREEN while the tool is absent.

## Internal behaviour

- Order of checks: (1) absence check on `context/tier_route.py` (T118 had not started); (2) four §11.4.273
  control needles; (3) the four fixtures, each with an independently re-derived `expected_route` block; (4) a
  discrimination check proving the fixtures distinguish the classes; (5) the T111-named paired-mutation proof.
- The expected routes are a DERIVED oracle (§11.4.245) written from plan.md T-E06 plus the task text, never
  read back from a future implementation.
- Because the whole interface is defined here, every field name, verb and exit meaning becomes binding on T118
  unless T118 records an evidenced deviation (§11.4.6).

## Edge cases

- Defining an interface from plan text is the acknowledged weakness: if T118 reasonably chooses a different verb
  name, this suite fails for a naming reason. The file's UNCONFIRMED note is the honest boundary.
- The RED state and a genuinely failing GREEN state both exit `0`/`1` in ways that only the banner text
  separates; a log-scraping consumer that reads exit status alone cannot tell them apart.
- The review-exclusion cases assert refusal, so an implementation that routes reviews to Opus-`xhigh` (arguably
  safe) still fails — exclusion, not escalation, is the pinned contract.

## Related scripts

- `test_tier_route_failclosed.sh` — the T121 finding regression that hardened two silent-routing shapes.
- `fixtures/tier_route/README.md` — the tier ladder and wire-format vocabulary.
- `test_token_stability_red.sh`, `test_tool_deferral_red.sh` — the sibling Phase E suites.
