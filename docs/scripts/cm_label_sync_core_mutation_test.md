# cm_label_sync_core_mutation_test.sh — the §1.1 proof that a missing tool is `2` (cannot determine), never `0`

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T04:36:00Z |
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

The paired mutation for `cm_label_sync_core.sh` (`CM-LABEL-SYNC-CORE`, §11.4.182). The gate asserts
the label bus core: the Go module, the daemon entry point, the `internal/bus` sources, the executable
`labelctl.sh` and the `CONTRACT.md` tokens.

A CLEAN disposable fixture root that MUST PASS under `--structural-only`, then eight independent
mutations on fresh copies, each of which must make the gate FAIL:

| # | Mutation |
| --- | --- |
| 1 | `go.mod` missing |
| 2 | `cmd/label-busd/main.go` missing |
| 3 | `internal/bus` has no Go source |
| 4 | `labelctl.sh` not executable |
| 5 | `CONTRACT.md` missing the `follow_active` token |
| 6 | `CONTRACT.md` absent |
| 7 | **`go` absent from `PATH`** without `--structural-only` → gate MUST exit `2` |
| 8 | **`grep` absent** → gate MUST exit `2` |

Cases 7 and 8 are the reason this pair is worth reading. A gate that cannot run its toolchain has
learned nothing; exit `2` (cannot determine) is the only honest answer, and the test asserts the exact
code rather than "non-zero". It also proves the `--structural-only` escape works: with that flag the
same absence is legitimate, because the structural half genuinely does not need the toolchain.

## Prerequisites

`bash`, `go`, `grep`, `sed`, `mktemp -d`, and the gate. Cases 7/8 build a `PATH` that deliberately
omits `go` and `grep`. Temp fixture under `$TMPDIR`, removed on `EXIT`. No network, no real-tree edit.

## Usage examples

```bash
bash scripts/gates/cm_label_sync_core_mutation_test.sh
```

## Exit-code contract

| Code | Meaning |
| --- | --- |
| `0` | gate FAILs on every mutation AND PASSes on the clean fixture |
| `1` | an expectation was violated |
| `2` | the gate script is missing |

**The same number carries three meanings in one run** and they must not be confused: the gate's
`2` = cannot determine (cases 7/8), this test's `2` = gate missing, and `0` from the test = all
expectations held. The `PATH="$nogrep" bash "$GATE" …; g=$?` lines and their printed verdicts are the
only unambiguous record.

## What a FAIL means, and the top three causes

1. **Case 7 or 8 returned `0`** — an absent toolchain reads as a pass. This is the §11.4.201(6)
    false-null at the toolchain layer and it is the single most dangerous outcome in the file.
2. **Case 5 survived** — a contract token is missing and the gate passes, so the documented contract
   and the implemented bus have silently diverged.
3. **Case 4 survived** — `labelctl.sh` is not executable, which on a fresh clone is indistinguishable
   from "the label bus does not exist".

## Related scripts

- `scripts/gates/cm_label_sync_core.sh` — the gate.
- `scripts/gates/cm_label_sync_adapters_mutation_test.sh`, `cm_label_sync_hooks_mutation_test.sh`, `cm_label_sync_mcp_mutation_test.sh`, `cm_label_sync_render_mutation_test.sh` — the other four label-sync pairs.
- `scripts/label-sync/` — the bus, daemon and `labelctl`.
- `Constitution.md` §1.1, §11.4.182, §11.4.201.

## Last verified

2026-12-05T04:36:00Z — read directly from `scripts/gates/cm_label_sync_core_mutation_test.sh`
(lines 1–28 and the tail). Not executed here.
