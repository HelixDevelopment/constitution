# p_rv7_fresh.sh — a reviewer probe driving three gate members the suite never exercises with a distinguishing input

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T05:53:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a wrong result means](#what-a-wrong-result-means)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

A **reviewer killer probe** (round 7) for `cm_submodule_pin_not_downgraded.sh`, using real git with **no
wrapper**. Invoked as `p_rv7_fresh.sh <gate>...`.

It exists because three gate members were **never driven with a distinguishing input** by the suite — a
member that is never given an input it can answer differently is unvalidated instrumentation, exactly the
§11.4.115(F) gap.

| Key | Input | Real gate answer | Control |
| --- | --- | --- | --- |
| `ITEM4` | `tracked_item CON-1234` (4 digits; the header says "3+ digits"), authoriser `ops` | `WAIVED (0)` | — |
| `ITEM3` | `tracked_item CON-046` | `WAIVED (0)` on every gate | the control that shows the waiver path works |
| `SELFTRAIL` | authoriser `"t "` (a **trailing** space) where the committer/author name is `t` | **refused (`1`)** | `SELFLEAD` |
| `SELFLEAD` | authoriser `" t"` (a **leading** space — the suite's own shape) | refused (`1`) | the suite's existing control |
| `HELPLONG` | `--help` | `0`, text printed | `HELPSHORT` |
| `HELPSHORT` | `-h` | `0`, text printed | — |

`SELFTRAIL` versus `SELFLEAD` is the pair that matters: the suite only ever exercised the **leading**-space
form, so a gate that trims only one end passes every existing fixture. A trailing space is the identical
defect from the other side, and the two together prove the trim is symmetric.

`ITEM4` pins the **3+ digits** claim in the header: a four-digit ticket id must be accepted, not just the
three-digit shape the fixtures use.

## Prerequisites

`bash`, `git`, `mktemp`. `GIT_CONFIG_GLOBAL` is redirected into the temp dir with `GIT_CONFIG_NOSYSTEM=1`,
and the author/committer name is forced to `t` so the authoriser comparisons are meaningful. `HOME` is **not**
reassigned.

## Usage examples

```bash
bash scripts/gates/cm_submodule_pin_not_downgraded_probes/p_rv7_fresh.sh \
    scripts/gates/cm_submodule_pin_not_downgraded.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | the probe ran; each gate's result is in its `KEY=` line |
| `9` | the temp dir could not be created — setup failure, never a verdict |

Output per gate: `KEY=<rc>/<n WAIVED> …`, and for the `HELP*` keys `<rc>/<n lines>`.

## What a wrong result means

1. **`SELFTRAIL` accepted (`WAIVED`)** — the authoriser trim is one-sided. Any name padded on the right
   self-authorises, which is the §11.4.271 authoriser-identity check defeated by whitespace.
2. **`ITEM4` refused** — a four-digit ticket id is rejected while the header advertises "3+ digits". The
   documented contract and the implementation disagree.
3. **`HELPLONG` non-zero or silent** — `--help` must print text and exit `0`; otherwise the gate cannot be
   introspected, and an operator's only recourse is reading the source.

## Related scripts

- `scripts/gates/cm_submodule_pin_not_downgraded.sh` — the gate under probe.
- `p_decide_oneway.sh`, `p_graph_missing.sh`, `p_safedir.sh` — the other three round-7 probes.
- `Constitution.md` §11.4.271, §11.4.115(F), §11.4.287.

## Last verified

2026-12-05T05:53:00Z — read directly from `scripts/gates/cm_submodule_pin_not_downgraded_probes/p_rv7_fresh.sh`
(lines 1–15). Not executed here.
