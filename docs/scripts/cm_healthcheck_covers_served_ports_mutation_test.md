# cm_healthcheck_covers_served_ports_mutation_test.sh — the §1.1 proof that a health check must cover every served port, with the false-null closed

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:15:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_healthcheck_covers_served_ports.sh`
(`CM-HEALTHCHECK-COVERS-SERVED-PORTS`, §11.4.201 / §11.4.254). The gate asserts that every port a
compose service serves is actually probed by its health check.

The motivating shape is named in the header — the **`BOB-138` class**: one service serving two ports
from one process, with a health check probing only the first. The second port can be dead while the
container reports healthy.

Nine FAIL-on-mutation cases and three PASS-on-clean negative controls. The FAIL cases are worth
reading because three of them are *false-null* and *blind* properties rather than content checks:

| # | Failure mode |
| --- | --- |
| 1 | the literal `BOB-138` shape — two served ports, only the first probed |
| 2 | a declared service with no health check at all |
| 3 | a **substring near-miss** — a health check probing `71870` while the service serves `7187` |
| 4 | an **undeclared** compose service that has a health check and/or ports — silence is not an exemption (§11.4.201(6)) |
| 5 | a **stale** manifest entry naming a service absent from the compose file |
| 6 | **zero services checked** — an empty manifest must FAIL, never quietly pass |
| 7 | **all-empty `serves` lists** — the same false-null by a different route |
| 8 | no python interpreter with PyYAML — the gate must FAIL, never SKIP and never PASS (§11.4.201(4)) |
| 9 | a missing input file |

Negative controls (must NOT fire): a service whose health check covers all its served ports; a
multi-service fixture using both list-form and string-form `test:` with a multi-port probe; and a
compose service with neither health check nor ports that is absent from the manifest — it publishes
nothing, so it is not "undeclared".

Case 3 is the one most gates get wrong: `71870` **contains** `7187`, so a scanner matching on
substring clears a service that is not actually probed.

## Prerequisites

`bash`, `python3` with PyYAML, the gate, and a writable `${TMPDIR:-/tmp}`. **No container runtime and
no live port is ever probed** — every fixture is inert YAML text the gate reads. The PyYAML shim for
case 8 is built by the test itself.

## Usage examples

```bash
bash scripts/gates/cm_healthcheck_covers_served_ports_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs-on-mutation AND PASSes-on-clean for every fixture pair (§1.1 proof holds) |
| `1` | a fixture did not produce its expected verdict — bluff gate, or a false-positive refusal |
| `-` | **no environment/BLIND code** |

## What a FAIL means, and the top three causes

1. **Case 6 or 7 passed** — an empty manifest produces a confident PASS. That is the false-null this
   gate exists to separate from a real success, and it is the defect class that has cost this
   repository the most.
2. **Case 3 passed** — substring matching. A port that merely appears as a substring of the probe
   counts as probed.
3. **A negative control failed** — the gate refuses a fully-covered service. That is a §11.4.201(1)
   FAIL-bluff, and it teaches operators to drop health checks altogether.

## Related scripts

- `scripts/gates/cm_healthcheck_covers_served_ports.sh` — the gate.
- `Constitution.md` §1.1, §11.4.201(1)(4)(6), §11.4.254, §11.4.260.

## Last verified

2026-12-05T04:15:00Z — read directly from
`scripts/gates/cm_healthcheck_covers_served_ports_mutation_test.sh` (lines 1–48 and the tail). Not executed here.
