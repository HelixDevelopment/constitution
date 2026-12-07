# cm_crash_free_release_gate.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Config format](#config-format)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Control needles (§11.4.201(6)/(7)(b))](#control-needles-11420167b)
- [Related scripts](#related-scripts)
- [Declared NOT-CHECKED gap (§11.4.6)](#declared-not-checked-gap-1146)
- [Last verified](#last-verified)

## Overview
The `CM-CRASH-FREE-RELEASE-GATE` gate for **§11.4.260(B)(2)** (observability extension,
2026-08-20). The anchor requires a crash-free users/sessions signal gated on a **locally
calibrated** threshold, and pins a rule a project must not soften: *"I treat a new signature
after a deploy as a release-blocker even at low volume."* The extension also records that the
anchor contains **no constitutional numeric** — thresholds *"change over time and by
version"* — so a hardcoded percentage in a gate would itself be the bluff (§11.4.6).

The crash backend and its calibration are **consumer DATA** (§11.4.28 / §11.4.35). This
project-agnostic repository ships no crash-reporting channel, so the gate reads a
consumer-declared config and decides whether the gate it *describes* is **complete and
un-softened**.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | the config exists at its declared path (default `config/crash_free_release.tsv`); absent ⇒ SKIP, never PASS |
| `C2` | structural | the closed schema is complete and well formed: `metric`, `threshold_pct`, `new_signature_blocks`, `calibration_record`, no unknown key |
| `C3` | semantic | `new_signature_blocks` is **`yes`** — the new-signature-blocks rule is unconditional |
| `C4` | semantic | `calibration_record` is non-empty — an un-cited threshold is a guess dressed as a gate (§11.4.201(8)) |

## Config format
```
# key<TAB>value
metric	crash-free-sessions
threshold_pct	99.5
new_signature_blocks	yes
calibration_record	CON-000
```
- `metric` — **closed set**: `crash-free-users` | `crash-free-sessions`.
- `threshold_pct` — numeric, `0 < n <= 100`. The **value is consumer DATA**: no number is
  mandated here, and the gate never supplies a default.
- `new_signature_blocks` — **closed set**: `yes` | `no`, and only `yes` passes.
- `calibration_record` — the tracked item id or evidence path that justifies the local number.

## Prerequisites
- `bash`, `awk`, `mktemp`.
- A consumer-declared config plus the recorded calibration evidence it cites. Without a
  config the gate SKIPs (exit 3) — it never invents a threshold and never PASSes on absence.

## Usage examples

```bash
# judge this repository (no config declared here: expect exit 3, SKIP)
scripts/gates/cm_crash_free_release_gate.sh

# judge a consumer project
scripts/gates/cm_crash_free_release_gate.sh --root /path/to/project

# a non-default config path (§11.4.35 consumer DATA)
scripts/gates/cm_crash_free_release_gate.sh --config config/release_gates.tsv
```

Paired §1.1 mutation test:

```bash
scripts/gates/cm_crash_free_release_gate_mutation_test.sh
```

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | PASS — the declared gate is complete, un-softened and locally calibrated |
| `1` | FAIL — a softened rule (`new_signature_blocks != yes`), an uncited threshold, or an illegal key/value |
| `2` | BLIND — a control needle could not be certified; no claim is made |
| `3` | SKIP — no config declared, or the config declares zero keys |
| `64` | usage error |

Both SKIP paths are proven load-bearing by the paired mutants
`GM4_absent_config_pass_not_skip` and `GM5_zero_keys_pass_not_skip`.

## Edge cases
- **No config** → SKIP (exit 3): the backend is consumer DATA, and a tree with no crash
  channel has no gate to referee.
- **`new_signature_blocks=no`** → FAIL. This is the anchor's own prohibition: a new
  signature must block **at any volume**, so `no` is a softened gate, not a configuration
  choice.
- **`calibration_record` empty** → FAIL: the threshold would be invented rather than
  calibrated.
- **`threshold_pct=not-a-number`** → FAIL (schema). A non-numeric threshold cannot gate
  anything.
- **An unknown key** → FAIL: the schema is closed, so a new key requires an anchor change,
  not a silent config extension.
- **A missing key** → FAIL via its own check (C3 for `new_signature_blocks`, C4 for
  `calibration_record`), never defaulted.

## Internal behaviour
`judge_config` emits one line per data row shaped `<lineno>\t<key>\t<reason>` (empty reason =
valid) and exits 3 when the file declares no key. `raw_of` reads a single key's value for the
C3/C4 rules. Both are defined before the control-needle block that certifies them, so the
needle exercises the same code path that judges production input.

## Control needles (§11.4.201(6)/(7)(b))
Before any verdict the same instruments run on a synthetic valid 4-key config (all four rows
must be seen, zero defects reported), and on carriers that must be rejected:
- a **non-numeric** `threshold_pct`;
- a config with **no** `calibration_record` (the C4 instrument must read nothing there while
  reading the known-present citation out of the valid needle — both polarities).

A needle that fails ⇒ BLIND (exit 2).

## Related scripts
- `cm_correlation_id_threaded_across_boundaries.sh` — sibling §11.4.260(B)(2) gate for the correlation id.
- `cm_cutting_edge_posture_always_on.sh` — sibling §11.4.260 gate over the readiness invariants.
- `cm_production_readiness_tracker_present.sh` — the tracker whose observability invariant this gate serves.

## Declared NOT-CHECKED gap (§11.4.6)
This gate proves the **declared** release gate is complete and un-softened. It reads no crash
data, computes no crash-free percentage, and does not prove the declared threshold is well
calibrated for the product — the calibration is the consumer's recorded evidence, cited and
not verified here.

## Last verified
2026-12-08 — on this repository exit 3 (SKIP, no config declared); on scratch roots exit 0
(valid), exit 1 (`new_signature_blocks=no`), exit 1 (no calibration), exit 1 (bad metric);
paired mutation suite `SUMMARY pass=12 fail=0`, `MUTATION PAIR VALID`.
