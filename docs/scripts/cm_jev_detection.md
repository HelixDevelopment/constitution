# cm_jev_detection.sh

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
Asserts the **decision-model detection record** required by **§11.4.279(D)**, **§11.4.282(D)** and **§11.4.286(D)**: it
must be **present, fresh, schema-valid, reasoned when empty, secret-free, provenanced** — and, critically, that
**endpoints claimed reachable actually probe reachable in THIS environment**. A detection record is the ledger of what
decision capacity exists; a record claiming capacity nobody probed is the §7.1/§11.4.279 bluff the anchor forbids.

Verdict vocabulary is `GREEN` / `RED` (not `PASS`/`FAIL`), with one `ok:`/failure line per clause. Clause 7
cross-checks an EMPTY record against llmctl's own registry, so "zero endpoints" must be consistent with what llmctl
reports — silence is not evidence of absence.

## Prerequisites
- `bash`, `jq`, `grep`, `sed`, `mktemp`.
- The detection record — default resolved from the shared resolver's `<evidence>/jev-detection.json`.
- Environment overrides (consumer DATA, §11.4.35; names only):
  - `JEV_DETECTION_FILE` — the detection record path;
  - `JEV_EVIDENCE_WINDOW_START` — epoch; `generated_at` / `probed_at` must be `>=` this (default `0`);
  - `JEV_PROBE_CMD` — probe command invoked as `"$JEV_PROBE_CMD <id> <url>"`; the **default is a fail-closed probe**,
    so a reachability claim requires an explicit probe mechanism;
  - `JEV_LLMCTL_BIN` — llmctl consulted by the clause-7 cross-check (guarded override: honoured only under
    `HELIX_TEST_MODE=1` with a path under the temp root; a named non-executable counts as absent);
  - `JEV_FIXTURE_ROOT` — root for resolving relative `tools.*.path` entries (default: the detection file's directory).
- Read-only.

## Usage examples
```bash
# the release-gating check with the resolver's default record
bash scripts/gates/cm_jev_detection.sh

# an explicit record
JEV_DETECTION_FILE=/tmp/jev-detection.json bash scripts/gates/cm_jev_detection.sh

# a real probe mechanism (without one, reachability claims fail closed)
JEV_PROBE_CMD=/usr/local/bin/jev-probe bash scripts/gates/cm_jev_detection.sh
```
No CLI flags are documented — the whole contract is environment-driven. `--quiet` and `--root` are **not** supported.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | `GREEN` — every clause holds. |
| `1` | `RED` — at least one clause fails (including a stale or inconsistent record). |
| `2` | BLIND — the record or a required input cannot be read, so no verdict is possible. |

## Edge cases
- **No probe mechanism configured** → reachability claims fail closed: the default probe refuses to certify anything
  (§11.4.252 fail-closed on a dangerous combination). A record that claims endpoints without a probe is not GREEN.
- **An empty record is allowed only if reasoned** and consistent with llmctl's registry (clause 7). Measured
  2026-12-04 the clause-7 line read `empty record consistent with llmctl's registry (or n/a: 3 endpoints)`.
- **A stale record** (outside `JEV_EVIDENCE_WINDOW_START`) is RED, not a skip.
- **Secrets must not appear** in the record (§11.4.10): the check is part of the schema/secret scan, so a key echoed
  into the record is a RED.
- **Measured RED on this checkout (2026-12-04)** — `CM-JEV-DETECTION: RED`, exit `1`. Read the `ok:`/failure lines to
  see which clause failed; the clause order is stable.

## Internal behaviour
1. Resolves the record path (`JEV_DETECTION_FILE` else the shared resolver's evidence path).
2. Schema-validates each record entry; rejects secrets; requires provenance fields.
3. Checks freshness against `JEV_EVIDENCE_WINDOW_START`.
4. Probes every claimed-reachable endpoint via `JEV_PROBE_CMD` (fail-closed default) and compares with the claim.
5. Clause 7: cross-checks an empty record against llmctl's registry via `JEV_LLMCTL_BIN`.
6. Emits one `ok:`/failure line per clause plus the `GREEN`/`RED` verdict.

## Paired mutation
`scripts/gates/cm_jev_detection_mutation_test.sh` is the §1.1 paired mutation and the file the release suite invokes.
It plants a record claiming a reachable endpoint the fail-closed probe cannot confirm (must go RED), a stale record
(must go RED), and a secret-bearing record (must go RED) — proving the clauses are load-bearing, not schema theatre.

## Related scripts
- `scripts/gates/cm_jev_wiring.sh` — whether the layer is actually wired into each agent home.
- `scripts/gates/cm_jev_token_reduction.sh` — the measured BEFORE/AFTER reduction proof.
- `scripts/gates/cm_jev_bootstrap_idempotent.sh` — wizard idempotency and the post-update trigger.
- `scripts/jev/bootstrap.sh` — the bootstrap wizard that produces the record.
- `Constitution.md` §11.4.279, §11.4.282, §11.4.286, §11.4.252 — the anchors.

## Last verified
2026-12-04T19:37:10Z — `bash scripts/gates/cm_jev_detection.sh` → exit `1`:

```text
CM-JEV-DETECTION ok: clause 7: empty record consistent with llmctl's registry (or n/a: 3 endpoints)
CM-JEV-DETECTION: RED
```
