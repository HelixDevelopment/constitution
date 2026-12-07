# cm_release_toggle_tracked_expiry.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T10:00:00Z |
| Status | active |
| Gate | `CM-RELEASE-TOGGLE-TRACKED-EXPIRY` |
| Anchor | §11.4.230(D.2), §11.4.197, §11.4.54 |
| Script | `scripts/gates/cm_release_toggle_tracked_expiry.sh` |
| Paired test | `scripts/gates/cm_release_toggle_tracked_expiry_mutation_test.sh` |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [What it actually checks](#what-it-actually-checks)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation test (§1.1)](#paired-mutation-test-11)
- [Related scripts](#related-scripts)
- [Honest boundary (§11.4.6)](#honest-boundary-1146)
- [Last verified](#last-verified)


## Overview

every release toggle declared in `config/release_toggles.tsv` carries a tracked removal item that resolves in the workable-items tracker, an unexpired ISO-8601 expiry, and a code location that still exists; a toggle past its expiry is a FAIL unless a §11.4.271 waiver removed it.

## Prerequisites

- bash 4+, plus the tools named in the script's header (`grep`, `awk`; `python3` or `sqlite3` where
  the subject needs strict parsing or a tracker join).
- A repository checkout; all paths are resolved inside `--root` (default: the repository this script
  lives in).

## Usage

```bash
bash scripts/gates/cm_release_toggle_tracked_expiry.sh [--root DIR] [--quiet]
bash scripts/gates/cm_release_toggle_tracked_expiry_mutation_test.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `64` usage. A BLIND verdict is never a pass.

## What it actually checks

parses a synthetic well-formed row and a synthetic expired row first (control needle), then validates every declared row against the tracker DB read-only (`file:…?mode=ro`).

## Edge cases

an unreachable tracker DB with no sqlite3 is BLIND for the join, never PASS; this repository currently declares ZERO release toggles, which the gate reports as an instrumented zero; a configuration option that selects between two shipped complete behaviours is NOT a release toggle (stated in the registry header).

## Internal behaviour

The gate names its subject, control-needles it before any verdict (§11.4.273, §11.4.201(6)), and
reports each check on its own line before the single `VERDICT:` line. It is read-only: nothing in
the repository is written.

## Paired mutation test (§1.1)

builds scratch registries with no expiry, an elapsed expiry, an unknown removal item, an unresolvable location, and a lowercase-kebab name violation, plus a valid unexpired row that must PASS.

## Related scripts

- `scripts/gates/gate_ledger.sh` and `scripts/gates/gate_ledger_deferrals.tsv` — the §11.4.227(A)
  ledger this gate was registered in before it landed.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs this gate and its pair.

## Honest boundary (§11.4.6)

The gate proves the DECLARED toggles are tracked and unexpired; it does not discover an undeclared switch in the tree (a separate, owed detector).

## Last verified

2026-12-06 — gate PASS on this tree, paired mutation test `SUMMARY pass=… fail=0`.
