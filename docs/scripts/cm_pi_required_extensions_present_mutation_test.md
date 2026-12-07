# scripts/gates/cm_pi_required_extensions_present_mutation_test.sh — §1.1 paired mutation shim for CM-PI-REQUIRED-EXTENSIONS-PRESENT (§11.4.304)

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T22:40:23Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [The mutations the delegated suite plants](#the-mutations-the-delegated-suite-plants)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

The §1.1 paired mutation for `CM-PI-REQUIRED-EXTENSIONS-PRESENT` — the gate that asserts every
host running Pi for this project carries the declared extension set (§11.4.304). A gate whose
mutants all survive is decoration, not enforcement.

**This file is a thin forwarder, and deliberately so.** The comprehensive mutation suite already
exists at `tests/extensions/test_pi_required_packages_mutation.sh` (8 mutations, including M7
which forces the suite RED on exactly its target). That suite is named after the *engine*
(`install_pi_required_packages.sh`) rather than after the *gate*, so the badge's pairing detector —
which looks for `<gate-name>_mutation_test.sh` — could not see it and reported the gate UNPAIRED,
leaving the Gates badge amber at 226/227.

The fix is this shim, not a rename: renaming would move a suite other callers may reference, and
copying the 8 cases here would create two sources of truth that drift (§11.4.251). The shim
delegates, so there is exactly one implementation. The header of this script records that
reasoning in place, which is why the guide does not restate it as history.

## Prerequisites

- `bash`.
- `tests/extensions/test_pi_required_packages_mutation.sh` present in the same checkout. If it is
  absent the shim exits `2` (BLIND) — never `0`, because a missing mutation suite is not a
  passing one (§11.4.201(6)).
- The delegated suite uses its own `mktemp` fixtures and writes no operator config: no `~/.pi`,
  `~/.claude` or `~/.config` is touched, and no network is used.

## Usage examples

```bash
# The delegated proof
bash scripts/gates/cm_pi_required_extensions_present_mutation_test.sh

# The gate it is paired with
bash scripts/gates/cm_pi_required_extensions_present.sh

# The delegated suite directly, if you want to skip the shim
bash tests/extensions/test_pi_required_packages_mutation.sh
```

Any arguments are forwarded verbatim to the delegated suite (`exec bash "$SUITE" "$@"`).

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every mutation was detected — the gate is load-bearing |
| `1` | at least one mutation survived — the gate is decoration for that class |
| `2` | BLIND — the delegated suite is missing |

The `2` carries its own explanation on stderr naming the absent path, so a CI log shows *why* it
could not run rather than a bare code.

## The mutations the delegated suite plants

Read from the delegated suite's own header; each breaks exactly ONE guarantee the anchor claims,
and is KILLED only when `tests/extensions/test_pi_required_packages.sh` turns RED under it:

| Mutation | Guarantee destroyed | Test that must go RED |
| --- | --- | --- |
| M1 `--check INSTALLS` | check-mode writes nothing | T11 |
| M2 `BOTH-REMEDIES FORCED` | one satisfier per capability group | T3 |
| M3 `READ FAILURE = EMPTY` | an unparsable surface is BLIND, not empty | T7 |
| M4 `FETCH FAILURE = SUCCESS` | a failed `pi install` is a SKIP, never a PASS | T4 |
| M5 `NO-CLI = PASS` | no Pi CLI is UNSUPPORTED, not satisfied | T6 |
| M6 `GATE DOWNGRADES FAIL` | a missing group is a FAIL, not a SKIP | T9 |
| M7 `OPERATOR FILE CLOBBERED` | operator entries and their order survive an install | T5 |

Each mutation is a byte-level edit of a COPY of the real script inside an explicit `mktemp -d`
sandbox (§11.4.287); the real scripts are never touched. The mutation programs are separate files
written into the sandbox, so no Python source is embedded in a shell string — a mis-quoted payload
is itself an executable hazard (§11.4.287(D)). The copy is handed to the suite through
`CONSTITUTION_PI_ENGINE` / `CONSTITUTION_PI_GATE`.

## Edge cases

- **A surviving mutation is reported as a failure of the delegated suite, never as a pass.** That
  is the whole point: the shim adds visibility, not leniency.
- **The shim forwards arguments**, so passing a selector the delegated suite understands is
  supported; passing one it does not is the delegated suite's error to report.
- **`CONSTITUTION_JEV_HOOK=off`** is exported by the delegated suite so a decision-layer hook on
  the host cannot perturb the fixtures.
- **Deleting or moving the delegated suite** turns this shim BLIND (`2`) — a fact worth knowing
  before "tidying" `tests/extensions/`.

## Internal behaviour

Resolve `SELF_DIR` from `BASH_SOURCE` with `pwd -P`, derive `ROOT` as two levels up, compute
`SUITE="$ROOT/tests/extensions/test_pi_required_packages_mutation.sh"`, test `-f` on it, print the
BLIND explanation with the §1.1/§11.4.201(6) citation if absent, and otherwise
`exec bash "$SUITE" "$@"`. There is no state of its own and no output of its own beyond the BLIND
path.

## Related scripts

- `scripts/gates/cm_pi_required_extensions_present.sh` — the gate under test.
- `tests/extensions/test_pi_required_packages_mutation.sh` — the delegated 8-mutation harness.
- `tests/extensions/test_pi_required_packages.sh` — the suite those mutations must turn RED.
- `scripts/agent_extensions/install_pi_required_packages.sh` — the engine both concern (§11.4.304).
- `scripts/agent_extensions/pi_required_packages.tsv` — the declared extension set (consumer DATA).
- `Constitution.md` §11.4.304, §1.1, §11.4.201(6), §11.4.251, §11.4.287.

## Last verified date

2026-12-05 — executed on this tree; the delegated suite reported
`test_pi_required_packages_mutation: PASS 8 FAIL 0` with M1–M7 each `ok … killed`, exit 0. The
mutation table above is read from the delegated suite's header block.
