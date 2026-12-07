# cm_llmctl_only_acquisition.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:56:39Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
Implements **CM-LLMCTL-ONLY-ACQUISITION** (§11.4.277(C)): models are acquired and run only
through the vendored llmctl, never through an ad-hoc `llama-server`/`llama-cli` launch, a
hand-written unit or a manual model download. The gate scans repository source for an
*invocation* (a command, an argv element handed to a process-spawning API, or a `.gguf`
fetch) and FAILs on each one outside `submodules/`.

## Prerequisites
`bash`, `grep`, `find`. No network, no model, no index required.

## Usage examples
```bash
scripts/gates/cm_llmctl_only_acquisition.sh                 # scan this repository
scripts/gates/cm_llmctl_only_acquisition.sh --scan-root /tmp/fixture   # scan a fixture tree
```
Exit codes: `0` PASS, `1` FAIL, `3` SKIP (`no_scannable_files` — never a silent PASS).

## Edge cases
- A **mention** is not an invocation: `echo "llama-server is forbidden"`, a comment line, or a
  prose string is not flagged (the golden-FALSE carrier case in the mutation test).
- The gate skips its own source file so its rule text and matcher lines cannot fire on it.
- Paths under `submodules/` are exempt — that is where the vendored llmctl lives.
- An empty tree is `SKIP`, never `PASS`, because a scanner that saw nothing has proved nothing.
- Declared limit (§11.4.6): a launcher reached through an indirect variable, an alias or a
  downloaded script is not modelled; only literal invocations are.

## Internal behaviour
`find` selects `*.sh|*.bash|*.py|*.pl|*.rb` outside `submodules/`, `docs/`, `.git/`,
`node_modules/`, `__pycache__/`. Comment lines are stripped, then three rules run: RULE A
(command position in a shell file), RULE B (launcher literal beside `subprocess`/`Popen`/
`os.system`/`Command::new`), RULE C (`curl`/`wget` on the same line as `.gguf`).

## Related scripts
`scripts/gates/cm_llmctl_only_acquisition_mutation_test.sh` (paired §1.1 test),
`scripts/gates/cm_constitution_never_enables_llmctl.sh`, `scripts/gates/cm_payg_default_cheap_tier.sh`.

## Last verified date
2026-12-06 — gate PASS over 2,061 scanned files; mutation test 7 passed / 0 failed.
