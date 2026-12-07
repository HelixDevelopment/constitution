# cm_jev_wiring.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:37:10Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Paired mutation](#paired-mutation)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
Asserts **§11.4.280(D)**, **§11.4.284(E)** and **§11.4.285(E)**: for every detected agent home under `$JEV_HOME`, the
decision layer is actually **wired** — not merely installed somewhere. Six clauses:

1. the **hook block** is present, per that agent's verified mechanics;
2. the **MCP `jev` registration** is present;
3. **env exports** are reachable from the launch path (`.config/jev/env`);
4. **opencode coverage-gap notes** are present (honest coverage, §11.4.280(C)) — the clause that keeps an
   un-interceptable call class from being silently claimed as covered;
5. **no decision endpoint appears in any chat-model/provider config** (§11.4.284(D)) — a decision endpoint wired into a
   chat-model config is a critical defect;
6. `jev-thresholds.json` is **schema-valid** when `JEV_MODE=enforce` (§11.4.285(E)).

Anchor context: §11.4.280 (per-agent decision-layer installation) — a layer installed into one agent home and absent
from another leaves that agent's calls undecided while the project reports the layer as present.

## Prerequisites
- `bash`, `jq`, `grep`, `sed`.
- Environment overrides (names only):
  - `JEV_HOME` — agent-home root to inspect (default `$HOME`);
  - `JEV_DETECTION_FILE` — detection record supplying clause-5 endpoint ids (default: the shared resolver's
    `<evidence>/jev-detection.json`; absent ⇒ clause 5 is skipped **with a note**).
- Read-only.

## Usage examples
```bash
# the release-gating check over every agent home under $HOME
bash scripts/gates/cm_jev_wiring.sh

# a single agent home
JEV_HOME=/home/someone bash scripts/gates/cm_jev_wiring.sh

# with an explicit detection record for the clause-5 endpoint check
JEV_HOME=/home/someone JEV_DETECTION_FILE=/tmp/jev-detection.json bash scripts/gates/cm_jev_wiring.sh
```
No CLI flags — the contract is environment-driven. `--quiet`/`--root` are **not** supported.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | `GREEN` — every applicable clause holds (or was skipped with a stated reason). |
| `1` | `RED` — at least one applicable clause fails. |
| `2` | BLIND — a required input could not be read. |

A **skipped clause is printed with its reason** (`skipped (mode=shadow, enforce not active)`), never silently treated
as satisfied.

## Edge cases
- **`JEV_MODE` not `enforce`** → clause 6 is skipped with the reason and does not affect the verdict. Measured
  2026-12-04: `ok: clause 6: skipped (mode=shadow, enforce not active)`.
- **Detection record absent** → clause 5 is skipped **with a note**; the gate does not invent an endpoint list.
- **A decision endpoint present in a chat-model config** → RED. This is the §11.4.284(D) critical defect: routing a
  decision endpoint as a chat model is a categorical wiring error, not a configuration preference.
- **An agent whose mechanics cannot intercept a call class** must carry the coverage-gap note (clause 4). Claiming
  full coverage without it is the §7.1 bluff.
- **The banner vocabulary is `GREEN`/`RED`**, and the run prints its resolved inputs (`home=… detection=…`) so a
  refusal is diagnosable without re-reading environment.

## Internal behaviour
1. Resolves `JEV_HOME` and the detection record.
2. Enumerates the agent homes under `JEV_HOME`.
3. Clauses 1–4 per agent home: hook block, MCP `jev` registration, launch-path env exports, coverage-gap notes.
4. Clause 5: scans every chat-model/provider config for any endpoint id from the detection record.
5. Clause 6: when `JEV_MODE=enforce`, schema-validates `jev-thresholds.json`; otherwise skips with a reason.
6. Prints one `ok:`/failure line per clause and the `GREEN`/`RED` verdict with the resolved inputs.

## Paired mutation
`scripts/gates/cm_jev_wiring_mutation_test.sh` is the §1.1 paired mutation and the file the release suite invokes. It
removes the hook block from a fixture agent home (must RED), inserts a decision endpoint id into a chat-model config
(must RED), and removes a coverage-gap note (must RED) — proving each clause can refuse.

## Related scripts
- `scripts/gates/cm_jev_detection.sh` — the detection record this gate consumes for clause 5.
- `scripts/gates/cm_jev_bootstrap_idempotent.sh` — the wizard that installs these artifacts.
- `scripts/gates/cm_jev_token_reduction.sh` — the measured reduction proof.
- `scripts/jev/bootstrap.sh`, `scripts/jev/jev-setup.sh` — the per-agent installer.
- `Constitution.md` §11.4.280, §11.4.284, §11.4.285 — the anchors.

## Last verified
2026-12-04T19:37:10Z — `bash scripts/gates/cm_jev_wiring.sh` → exit `0`:

```text
CM-JEV-WIRING ok: clause 6: skipped (mode=shadow, enforce not active)
CM-JEV-WIRING: GREEN (inputs: home=/home/milosvasic detection=/home/milosvasic/.local/state/jev/evidence/jev-detection.json)
```
