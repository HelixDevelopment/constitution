# cm_payg_default_cheap_tier_mutation_test.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Case inventory (28)](#case-inventory-28)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The **paired §1.1 mutation test** for §11.4.301 and for the `CM-PAYG-DEFAULT-CHEAP-TIER` gate. It is
also the executable DEFINITION of "default-deny": the only accepted opt-in value is exactly `1`, and
this suite proves every plausible-but-not-explicit spelling (`true`, `TRUE`, `yes`, `on`, `0`, `2`,
`01`, `false`, `" 1"`, `"1 "`, empty, unset) is refused.

## Prerequisites
`bash`, `mktemp`, `grep`, `awk`, `sed`, plus the gate and the policy library beside it. No host state:
every case builds its **own** temporary providers directory, so the suite never reads — and never
mutates — a real provider `.env` (§11.4.10).

## Usage examples
```bash
scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh            # summary only
scripts/gates/cm_payg_default_cheap_tier_mutation_test.sh --verbose  # + per-case rc/output
```
Exit 0 only when every case passes; a single red case exits 1 and names the case.

## Case inventory (28)
| # | Case | Assertion |
| --- | --- | --- |
| 1 | cheap default | PASS 0 — the gate is not a blanket refuser |
| 2 | expensive default, no opt-in | FAIL 1 |
| 3 | `HELIX_ALLOW_EXPENSIVE_MODELS=1` | PASS 0, counted `OPT-IN-PERMITTED` |
| 4–12 | `true`/`yes`/`on`/`TRUE`/`0`/`2`/`01`/`false`/`" 1"`/`"1 "` | FAIL 1 each — default-deny |
| 13–14 | empty and unset | FAIL 1 each |
| 15 | allowlist with a written reason | PASS 0, counted `REGISTERED-EXCEPTION` |
| 16 | allowlist with a BLANK reason | FAIL 1 — a blank reason is not an exception |
| 17–18 | `fable` with the flag, and `fable` allowlisted | FAIL 1 both — unconditional (§11.4.209/.231) |
| 19 | unclassified id | FAIL 1, counted `UNCLASSIFIED` separately |
| 20 | unclassified id + opt-in | PASS 0 (the operator accepted an undetermined tier) |
| 21 | `CMA_PROVIDER_MODEL` unset | FAIL 1 (§11.4.6) |
| 22–23 | zero `*.env`, and a missing providers dir | SKIP 3 — never PASS |
| 24 | deliberately broken policy library | BLIND 2 — never PASS |
| 25 | control needles | printed; the suite does not trip BLIND |
| 26–28 | resolver unit matrix | classification + the full permission matrix |

## Internal behaviour
Each case writes a one-line `.env` into a fresh `mktemp -d` sandbox, invokes the gate with an explicit
environment (`env -u HELIX_ALLOW_EXPENSIVE_MODELS …` so the caller's shell can never pre-satisfy a
case), and asserts BOTH the exit code and a required verdict substring. Asserting the substring matters:
a gate that returned the right number for the wrong reason would otherwise pass. The sandbox is removed
on `EXIT`/`INT`/`TERM`, and a `case` guard refuses to remove anything that is not its own child
(§11.4.287).

## Related scripts
- `scripts/gates/cm_payg_default_cheap_tier.sh` — the gate under test.
- `scripts/lib/model_cost_policy.sh` — the resolver the unit matrix exercises.
- `docs/scripts/cm_payg_default_cheap_tier.md` — the gate's guide.

## Last verified date
2026-12-05 — 28/28 GREEN. Two genuine bugs in the suite itself were found and fixed by running it (an
allowlist fixture keyed on the directory name instead of the alias name, and an `UNCLASSIFIED`
counter that did not move into the opt-in branch) — evidence the suite is load-bearing rather than
agreement-shaped.
