# flake_ledger.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:46:00Z |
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

`flake_ledger.py` implements the DEC-15 flaky-gate rule mechanically: **a gate whose verdict differs across
≥ 2 of its last 10 runs on an unchanged cache key is flaky.** It records verdicts, classifies gates as STABLE
or FLAKY, answers whether a gate is cache-eligible, lists the quarantined set, and ratchets the quarantine
count so it cannot grow unnoticed.

The reason this exists as a ledger rather than a flag: a flaky gate that keeps voting is *worse* than a
missing gate, because a red that everyone has learned to re-run destroys the meaning of every other red.
Quarantine only works if it is recorded, scoped to a cache key, and counted.

Plan.md T-C09; FR-007, FR-022; tasks.md T076. Guard: `tests/test_flake_ledger_red.sh` (T059) plus
`tests/fixtures/flake_ledger/`.

## Prerequisites

- `python3`, a ledger state file (created on first `record`).
- No dedicated contract file; T059's header is the authoritative wire format. `common-conventions.md`'s
  open-gap list names this tool explicitly.

## Usage examples

```bash
python3 scripts/fastcycle/gates/flake_ledger.py record \
  --gate G-042 --key abc123 --verdict FAIL
python3 scripts/fastcycle/gates/flake_ledger.py classify --gate G-042
python3 scripts/fastcycle/gates/flake_ledger.py cached --gate G-042
python3 scripts/fastcycle/gates/flake_ledger.py list-quarantined
python3 scripts/fastcycle/gates/flake_ledger.py ratchet
```

## Exit codes

| Subcommand | `0` | `1` | `2` |
| --- | --- | --- | --- |
| `record` | recorded: `RECORDED gate=<id> key=<key> verdict=<v> history_len=<n>` | — | a `--verdict` outside `{PASS,FAIL}` |
| `classify` | `STABLE gate=<id>` | `FLAKY gate=<id> quarantined=true` + detail | — |
| `cached` | no current quarantine entry — the gate is **cache-eligible** | gate **is** quarantined: `EXCLUDED gate=<id> reason=flaky` | — |
| `list-quarantined` | one gate id per line, sorted, possibly empty | — | — |
| `ratchet` | `RATCHET-INIT` on the first run, `RATCHET-OK` when at or below baseline | `RATCHET-VIOLATION count=<n> baseline=<b>` | — |

Note the polarity of `cached`: **exit `0` means "cacheable"**. A caller that reads `0` as "blocked" inverts
the entire mechanism, and a caller that reads `1` as a tool error will report quarantined gates as
instrument failures.

## Internal behaviour

- **The rule is keyed on the cache key, not on time.** Two verdicts on *different* keys are not evidence of
  flakiness; only disagreement on an unchanged key counts. That is what distinguishes a genuine product
  regression from a flaky gate.
- **Quarantine is the ledger's own state**, so it survives across runs and across agents; there is no in-memory
  exclusion that a restart forgets.
- **`ratchet` is monotone-decreasing**, the same shape as the repo's other ratchets: the first run writes a
  baseline, later runs must stay at or below it, and growth is a violation rather than a warning.
- **This module does not import the reference detector.** T059's own reference detector lives under
  `tests/lib/` and this file deliberately avoids even naming its token: T059's Section A control needle greps
  `gates/*.py` for that module-name token as a proxy for "did not import it", and a mere textual mention in a
  docstring is a carrier the needle cannot distinguish from a real import (§11.4.201(7)(a)). The
  implementation is independent on purpose (§11.4.240 producer ≠ verifier).

## Edge cases

- **A gate with fewer than 10 recorded runs** cannot have ≥ 2 disagreements in its last 10; it classifies
  STABLE, which is "not yet evidence of flakiness", not "proven reliable".
- **A verdict flip and then a flip back** — two changes in the window — is flaky; the window is a set, not a
  trajectory.
- **`record` with a new key** keeps the old key's history: the ledger accumulates per key.
- **`list-quarantined` printing nothing** is a clean answer (`0`), not a missing instrument.

## Related scripts

- `catchset_compare.py` — the harness that proves a non-quarantined configuration still catches its
  defects.
- `verdict_cache.py` — the cache this tool's `cached` answer gates.
- `scripts/fastcycle/lib/triple_harness.sh` — the guard test's runner.
