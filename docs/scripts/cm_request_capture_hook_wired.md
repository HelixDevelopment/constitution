# cm_request_capture_hook_wired — operator guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T22:40:00Z |
| Status | active |
| Anchor | §11.4.210 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)


## Overview

Asserts that the zero-loss prompt intake is **mechanically wired**: `.claude/settings.json` declares a `UserPromptSubmit` hook, the command it runs resolves to an existing executable script in the tree, and that script appends the §11.4.208 request-history ledger. This is the §11.4.210 promotion of the §11.4.208(D) hook from follow-up to mandatory.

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
bash scripts/gates/cm_request_capture_hook_wired.sh

# judge another checkout
bash scripts/gates/cm_request_capture_hook_wired.sh --root /path/to/project

# the paired §1.1 mutation test (proves the gate can FAIL)
bash scripts/gates/cm_request_capture_hook_wired_mutation_test.sh
```

The command extraction prefers a JSON-aware read (so a pretty-printed or single-line settings file both work) and falls back to a textual line scan when `python3` is unavailable.

## Edge cases

- A `UserPromptSubmit` event with no `command` FAILs: an event with no command captures nothing.
- An unrelated prompt hook occupying the event FAILs, because it does not append the ledger — the gate checks what the hook DOES, not that an event exists.
- A settings file without a `hooks` key BLINDs the gate; a project with no `.claude/settings.json` SKIPs.

## Internal behaviour

The hook block is read format-tolerantly; each declared command is scanned for a repository-relative `.sh`/`.py` path, which is then required to exist, to be executable or shebanged, and to reference the append mechanism.

## Related scripts

- `scripts/label-sync/hooks/label-sync-prompt.sh` — the wired capture hook in this repository.
- `docs/requests/history.md` — the §11.4.208 ledger the hook appends to.

- `scripts/gates/cm_request_capture_hook_wired_mutation_test.sh` — the paired §1.1 mutation test.
- `config/constitution_rules_sweep.tsv` — the §11.4.32 sweep row that runs the
  gate together with its pair.

## Last verified

2026-12-07 — gate PASS against `main` of this repository; the paired mutation
test reports every sub-case GREEN.
