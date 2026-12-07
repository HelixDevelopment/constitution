# cm_pi_required_extensions_present.sh — the declared Pi extension set must be on the host

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T19:09:48Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

`CM-PI-REQUIRED-EXTENSIONS-PRESENT` enforces §11.4.304 at every pre-build and
review sweep: a host that runs Pi for this project MUST carry the **declared** Pi
package set. The rule exists because a missing package degrades silently — no
command fails, no test reddens, the capability is simply absent — so the
requirement is asserted here rather than trusted to prose (§11.4.205). The named
instance is `pi-spinner-cpu`: with the working spinner, pi redraws the entire
transcript 12×/s while the agent works (~40% of a CPU core fullscreen, ~18%
regular, versus 4–6% without it), which makes a long session appear STUCK.

The gate is **read-only**. It runs
`scripts/agent_extensions/install_pi_required_packages.sh --check`: nothing is
installed, no network call is made, every surface is read. It then maps that
result onto its own verdict.

## Prerequisites

- `bash`, `python3`, and the engine + declaration beside this repository's
  `scripts/agent_extensions/` (both are checked in).
- No `pi` CLI is required for the gate to run — its absence is a SKIP, not an error.

## Usage examples

```bash
# The standard sweep invocation (asserts the operator's real home).
bash scripts/gates/cm_pi_required_extensions_present.sh

# Assert a fixture home (tests; the operator's ~/.pi is never written).
bash scripts/gates/cm_pi_required_extensions_present.sh --home /tmp/fixture-home

# Quiet: PASS/INFO detail suppressed, FAIL/BLIND/SKIP always printed.
bash scripts/gates/cm_pi_required_extensions_present.sh --quiet
```

Exit codes — a SKIP is never a pass:

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every declared required group is satisfied on this host |
| 1 | FAIL | a declared required group is unsatisfied while pi **is** present (the engine runs in `--check` mode, so its "deferred" result means *violated* here) |
| 2 | BLIND | the settings surface could not be read while pi is present, or the declaration itself is missing/empty — an uninspected surface is never clean (§11.4.201) |
| 3 | SKIP | no `pi` CLI on this host — the requirement is latent (§11.4.96). Never reported as PASS |

## Edge cases

- **No pi on the host → SKIP (3), never PASS.** A host that does not run the agent
  harness cannot violate its extension set; claiming PASS would be a false clean.
- **An alternative satisfier is enough.** Where the declaration offers an
  alternative remedy for one defect, the group is satisfied by either member; a gate
  demanding both would be the §11.4.201(1) false-positive refusal this gate must not
  become.
- **The gate never installs.** A FAIL prints the exact remediation command and exits;
  applying it is the operator's act (§11.4.287/§11.4.10 — no agent edits the
  operator's live configuration on its own initiative).
- **A missing or empty declaration is BLIND (2)**, not PASS: an unreadable
  declaration asserts nothing either way.

## Internal behaviour

1. Resolve `--root` (default: two levels above this script) and validate that the
   engine and the declaration exist and are non-empty.
2. Run the engine with `--check --data <declaration> --quiet` (plus `--home` when
   given), capturing its output and exit status.
3. Map: `0`→PASS, `1`→FAIL, `2`→BLIND, `3`→**FAIL** (see the table), `5`→SKIP, any
   other status→BLIND (an unrecognised status asserts nothing).
4. Print one `VERDICT:` line. The engine's own summary is always echoed so the
   decision is auditable.

## Related scripts

- `scripts/agent_extensions/install_pi_required_packages.sh` — the engine (detect /
   install / verify both surfaces).
- `scripts/agent_extensions/pi_required_packages.tsv` — the declared set (DATA).
- `scripts/agent_extensions/host_pi_packages.tsv` — the whole `packages` surface and
   the duplicate register.
- `tests/extensions/test_pi_required_packages.sh` — covers this gate (T9/T10) and is
   the mutation target for the FAIL→SKIP downgrade (M6).

## Last verified date

2026-12-05 — PASS on this host with the authoritative `working-indicator` member
present on both surfaces; FAIL path proven against a fixture home, and the
FAIL→SKIP downgrade killed by the paired mutation suite.
