# cm_label_sync_render_mutation_test.sh — the §1.1 proof that the status-line renderer never passes command text as an argument

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:39:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit-code contract](#exit-code-contract)
- [What a FAIL means, and the top three causes](#what-a-fail-means-and-the-top-three-causes)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The paired mutation for `cm_label_sync_render.sh` (`CM-LABEL-SYNC-RENDER`, §11.4.182). The gate asserts
the label renderers: `statusline.sh` present, `labelrun` executable, `title.sh` carrying its §11.4.18
header, `shell-hook.sh` parseable, `RENDERERS.md` documenting `UNCONFIRMED`, and — the load-bearing
part — that `shell-integration.bash` never passes `$BASH_COMMAND` **as an argument** to the helper.

A CLEAN disposable fixture root that MUST PASS under `--structural-only`, then ten mutations plus one
environment case:

| # | Mutation |
| --- | --- |
| 1–2 | `statusline.sh` missing / `labelrun` not executable |
| 3–4 | `title.sh` lacks the §11.4.18 header / `shell-hook.sh` has a syntax error |
| 5–6 | `RENDERERS.md` missing / lacks `UNCONFIRMED` |
| 7 | `shell-hook.sh` drops the **ARGV0-ONLY secret-policy** statement |
| 8 | `shell-integration.bash` passes `$BASH_COMMAND` as an argument (`--cmd`) |
| 9 | `shell-integration.bash` passes `$BASH_COMMAND` as `--argv0` |
| 10 | `shell-integration.bash` pipes command text to the helper |
| 11 | `jq`/`go`/`python3` absent, no `--structural-only` → gate MUST exit `2` |

Cases 8–10 are the same hazard by three routes. `$BASH_COMMAND` is the **raw command line the operator
typed**, so any path that ships it to the helper as an argument, as `argv0`, or through a pipe, imports
credentials into the label bus. Case 7 is the statement that forbids exactly that; deleting it must
fail, or the policy is only documentation.

Case 11 is the toolchain false-null: absent tools mean cannot-determine (`2`), never a pass, and the
test asserts the exact code.

## Prerequisites

`bash`, `jq`, `go`, `python3`, `sed`, `mktemp -d`, and the gate. Case 11 builds a `PATH` with those
three absent. Temp fixture under `$TMPDIR`, removed on `EXIT`. No network, no real-tree edit.

## Usage examples

```bash
bash scripts/gates/cm_label_sync_render_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs on every mutation AND PASSes on the clean fixture |
| `1` | an expectation was violated |
| `2` | the gate script is missing (the gate's own `2` in case 11 means cannot-determine) |

## What a FAIL means, and the top three causes

1. **Case 8, 9 or 10 survived** — `$BASH_COMMAND` reaches the helper. That is a credential-exfiltration
   path (§11.4.10) into a component that renders a status line on every prompt.
2. **Case 7 survived** — the ARGV0-ONLY policy statement was deleted and nothing objected, so the next
   edit is unconstrained.
3. **Case 11 returned `0`** — an absent toolchain reads as a pass; every renderer check is then
   vacuously green on a machine that cannot run them.

## Related scripts

- `scripts/gates/cm_label_sync_render.sh` — the gate.
- `scripts/gates/cm_label_sync_adapters_mutation_test.sh`, `cm_label_sync_core_mutation_test.sh`, `cm_label_sync_hooks_mutation_test.sh`, `cm_label_sync_mcp_mutation_test.sh` — the other four label-sync pairs.
- `Constitution.md` §1.1, §11.4.182, §11.4.10, §11.4.201.

## Last verified

2026-12-05T04:39:00Z — read directly from `scripts/gates/cm_label_sync_render_mutation_test.sh`
(lines 1–30 and the tail). Not executed here.
