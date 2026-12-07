# cm_handoff_resumption_prompt_present — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T22:40:00Z |
| Status | active |
| Anchor | §11.4.131 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Asserts that the continuation document carries a **runnable** resumption prompt: a resumption/handoff section heading, at least one fenced code block inside that section, at least `--min-commands` (default 3) non-comment command lines in that block, and a `git fetch` step so a new session obeys §11.4.37 fetch-before-edit rather than re-deriving stale state.

The verdict contract is the same in every branch: **0** PASS, **1** FAIL, **2**
BLIND (an input the instrument cannot read — never PASS, §11.4.201(4)), **3**
SKIP (the subject is genuinely absent — latent binding per §11.4.96, never PASS).
A control needle is consulted before any PASS or any empty-derived verdict, so a
blind instrument reports blindness rather than a clean zero (§11.4.201(7)(b),
§11.4.273).

## Prerequisites

- `bash` 4+ with `grep`, `sed`, `awk`.
- Read-only: the gate writes nothing and executes none of the commands it
  inspects.
- No network, no credentials, no database.

## Usage examples

```bash
# the default: judge the gate's own repository
bash scripts/gates/cm_handoff_resumption_prompt_present.sh

# judge another checkout
bash scripts/gates/cm_handoff_resumption_prompt_present.sh --root /path/to/project

# the paired §1.1 mutation test (proves the gate can FAIL)
bash scripts/gates/cm_handoff_resumption_prompt_present_mutation_test.sh
```

Tuning knobs: `--doc <rel path>` (default `docs/CONTINUATION.md`) and `--min-commands <N>` (default 3). A consumer with a longer prompt raises the floor; the gate never lowers it below 3 by default.

## Edge cases

- Prose inside the fence is not a command: an empty or narrative block FAILs the floor.
- The section scan stops at the next heading, so a runnable block elsewhere in the document cannot satisfy it (§11.4.201(7)(a) match the thing, not a carrier).
- A document with no continuation/resumption/status token at all BLINDs the gate; a project with no continuation document SKIPs.

## Internal behaviour

The section body is extracted with `awk` between the matched heading and the next heading of any level; fenced blocks are tracked with a toggle so only in-fence lines count, and `#` comment lines inside the fence are ignored.

## Related scripts

- `docs/CONTINUATION.md` — the §12.10 continuation document this gate judges.

- `scripts/gates/cm_handoff_resumption_prompt_present_mutation_test.sh` — the paired §1.1 mutation test.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs the
  gate together with its pair.

## Last verified

2026-12-07 — gate PASS against `main` of this repository; the paired mutation
test reports every sub-case GREEN.
