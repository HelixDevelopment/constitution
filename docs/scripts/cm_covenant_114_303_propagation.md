# cm_covenant_114_303_propagation.sh — §11.4.303 anchor-block integrity (CM-COVENANT-114-303-PROPAGATION)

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview

Asserts that anchor **§11.4.303** reaches every owned governance carrier as a real BLOCK, exactly
once, byte-identical everywhere (§11.4.227(B), §11.4.157 lockstep, §11.4.35 inheritance).

The anchor it enforces, in one line:

> Sensitive data lives only in a PRIVATE nested git submodule; every key, token, credential,
> certificate, personal record and sensitive configuration a project keeps under version control is
> committed ONLY to a private own-org repository nested as a submodule at a declared path (User
> mandate, 2026-11-30).

What a block is, and is not: the engine counts **block-starts** — a line beginning with the anchor
marker (`**§11.4.303`, `### §11.4.303`, or `- §11.4.303`, boundary-checked so `3030` never
prefix-matches `303`). A mid-sentence citation such as "per §11.4.303(A) …" is a **carrier** and
never counts (§11.4.201(7)(a)). Zero block-starts in a discovered carrier is MISSING; more than one
is DUPLICATION (the F7 class); one block per carrier whose body differs from its peers is
DIVERGENT. All three are FAIL.

This file is a GENERATED THIN WRAPPER (§11.4.251 role-as-data-pack): its only content is the gate
name, which it resolves to `11.4.303` through `covenant_propagation_anchors.tsv`. The ~400-line
check lives once in `lib/covenant_propagation_engine.sh`. **Edit the engine or the data pack, never
this file** — `covenant_propagation_wrappers_generate.sh --check` will fail you.

## Prerequisites

- `bash`, `scripts/gates/lib/covenant_propagation_engine.sh`,
  `scripts/gates/lib/pointer_carrier.sh`, and `scripts/gates/covenant_propagation_anchors.tsv`
  (which must carry the row `CM-COVENANT-114-303-PROPAGATION<TAB>11.4.303`).
- At least one carrier (`CLAUDE.md`, `AGENTS.md`, `QWEN.md`, `GEMINI.md`) discoverable under the
  root. The engine excludes vendored trees (`node_modules`, `.git`, `out`, `build`, `dist`,
  `prebuilts`, `external`, `vendor`, `target`) plus any checked-in, per-row justified exclusion.
- Read-only: no network, no commit, no device mutation.

## Usage examples

```bash
# against the canonical repo root (default: $CONSUMER_ROOT, else "..")
bash scripts/gates/cm_covenant_114_303_propagation.sh

# against a consumer fleet, FAIL lines only
bash scripts/gates/cm_covenant_114_303_propagation.sh --root /path/to/consumer --quiet

# the whole anchor family at once
bash scripts/gates/covenant_propagation_suite.sh
```

Measured on this tree 2026-12-05:

```text
CM-COVENANT-114-303-PROPAGATION: 4 single-block-PRESENT, 35 POINTER-INHERITANCE-SKIP,
0 MISSING/DUPLICATED, 0 DIVERGENT (anchor 11.4.303) under /home/milosvasic/Projects/constitution
✅ … PASS — every owned carrier carries exactly one byte-identical §11.4.303 block
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | every discovered owned carrier carries exactly ONE §11.4.303 block, all byte-identical |
| `1` | MISSING, DUPLICATED or DIVERGENT in at least one owned carrier |
| `2` | environment error / BLIND — the shared engine is unreadable, the gate name is unknown to the data pack, the root is absent, no carriers were discovered, or the control-needle self-test failed |

There is **no SKIP exit code.** A §11.4.35 pointer-inheritance carrier (one with a real,
non-fenced, line-anchored `## INHERITED FROM …` heading) legitimately carries zero per-anchor
blocks and is reported as a per-carrier `⏭ POINTER-INHERITANCE-SKIP` **line** inside an overall
`0`/`1` verdict — never as an exit status. An unrun check must not be readable as a pass.

## Edge cases

- **A bare `§11.4.303` mention is not a block.** Adding a citation to a carrier does not fix a
  MISSING finding; it is a carrier and never counts (§11.4.201(7)(a)).
- **Prefix-sharing decoys do not match.** `§11.4.3030` must not be read as a §11.4.303
  block-start; the `ANCHOR-BOUNDARY` fixture in the paired mutation pins this.
- **A block inside a fenced code block does not count** (`FENCE-MISSING`). A corpus can then
  *document* the anchor without carrying it.
- **Pointer-inheritance consumers are an honest SKIP, not a MISSING** (§11.4.201(1)): refusing
  every pointer carrier would be a false-positive refusal that blocks a compliant consumer.
- **A compact/pointer entry is compared via its target** — the target must exist, must not carry
  the block twice, must be byte-equal, and must not be reachable through a `..` escape. Each of
  those is a FAIL-expected fixture.
- **A consumer-only `## ` section after the block is not part of the block** (`H2-BOUNDARY`), so a
  downstream project may extend its own carrier without manufacturing a divergence.

## Internal behaviour

`set -euo pipefail`; resolve `_engine` beside the script (`dirname "${BASH_SOURCE[0]:-$0}"`), fail
`2` if unreadable, source it, and dispatch `covenant_propagation_main "$GATE" "$@"`. All real work
— carrier discovery, exclusion filters, block extraction with boundary checks, the control-needle
self-test, hash comparison across carriers, compaction handling and the summary line — is in the
engine. This wrapper contributes only `GATE="CM-COVENANT-114-303-PROPAGATION"`.

## Related scripts

- `scripts/gates/lib/covenant_propagation_engine.sh` — the one real check.
- `scripts/gates/covenant_propagation_anchors.tsv` — the data-pack row for this gate.
- `scripts/gates/covenant_propagation_wrappers_generate.sh --check` — drift gate for the wrappers.
- `scripts/gates/covenant_propagation_suite.sh` — the whole family in one run.
- `scripts/gates/cm_covenant_114_303_propagation_mutation_test.sh` — the §1.1 paired mutation.
- `Constitution.md` §11.4.303, §11.4.227(A)/(B), §11.4.201(1)/(7)(a), §11.4.157, §11.4.35,
  §11.4.251.

## Last verified date

2026-12-05 — the gate was executed against this tree and returned `0` with the summary line quoted
above; the wrapper and the engine were read at source. The PASS is that run's own output, not a
recollection.
