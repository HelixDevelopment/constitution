# cm_label_sync_hooks.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [(1) Structural — always, fixture-mutation-tested](#1-structural-always-fixture-mutation-tested)
  - [(2) Behavioural — no daemon or binaries needed](#2-behavioural-no-daemon-or-binaries-needed)
  - [(3) Runtime — needs `jq` + `go` (or `LS_TEST_BIN`)](#3-runtime-needs-jq-go-or-ls_test_bin)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-LABEL-SYNC-HOOKS` for the label-sync **hooks + wiring** stream: **§11.4.182** (labels), **§11.4.208 /
§11.4.210** (the request ledger) and **§11.4.228(D) / §11.4.164** (auto-wiring).

The gate asserts, against a constitution root, that the hook scripts, the alias-switch signal, the toolkit
wrapper, the installer, the post-update wiring and the documentation are present, documented and genuinely
working.

### (1) Structural — always, fixture-mutation-tested

| Id | Asserts |
| --- | --- |
| (a) | `scripts/label-sync/hooks/` contains `label-sync-lib.sh`, `label-sync-{session-start,prompt,agent-register,subagent-start,subagent-stop,stop,session-end,model-switch,alias-switch}.sh` and `request_history_append.sh` — each present, `bash -n` clean, and carrying a §11.4.18 header (Purpose / Usage / Exit); every executable entry point is `+x` |
| (b) | `scripts/label-sync/install_label_sync.sh` is executable and header'd |
| (c) | `scripts/label-sync/toolkit/cma_label_hook.sh` is present and header'd |
| (d) | `scripts/label-sync/prove_hook_mutations.sh` and `scripts/hooks/test_label_sync_hooks.sh` are present |
| (e) | `docs/label-sync/HOOKS.md` is present and names the load-bearing tokens: the events, the installer flags, rollback, §11.4.208 / §11.4.228, and `UNCONFIRMED` |
| (f) | `scripts/post_update_hook.sh` **wires** the installer (`install_label_sync` + `LABEL_SYNC_AUTOWIRE`) and defaults to **non-destructive** (dry-run) |

### (2) Behavioural — no daemon or binaries needed
Every event hook given **garbage stdin** exits 0 and prints **nothing**. This is the §11.4.201 "assert the real
condition" discipline: a hook that blocks a session or pollutes stderr on malformed input is broken, and no
amount of structural presence checking would notice.

### (3) Runtime — needs `jq` + `go` (or `LS_TEST_BIN`)
The full hermetic suite `scripts/hooks/test_label_sync_hooks.sh` exits 0. Skipped only with
`--structural-only`.

## Prerequisites
- `bash`, `grep`, `jq`, `git`.
- For the runtime suite: `go` to build the binaries, or `LS_TEST_BIN` pointing at pre-built ones.
- `CONSTITUTION_ROOT` env override for `--root` (the argument wins).

## Usage examples
```bash
# the full invocation
bash scripts/gates/cm_label_sync_hooks.sh

# structural + behavioural only, no Go build
bash scripts/gates/cm_label_sync_hooks.sh --structural-only

# explicit root
bash scripts/gates/cm_label_sync_hooks.sh --root /path/to/constitution
```
Flags: `--root <dir>`, `--structural-only`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Everything passed. With `--structural-only` this is **explicitly labelled** `PASS (STRUCTURAL ONLY — runtime behaviour NOT verified)`. |
| `1` | At least one check FAILed. |
| `2` | **CANNOT DETERMINE** — bad usage, the root is missing, the runtime tools (`jq`/`git`/`go`) are absent, or the suite itself exited 2 (environment). |

The `2` here is named **CANNOT DETERMINE**, and it is the correction of a measured defect: the gate **used to
print an honest-looking SKIP and still PASS (exit 0)**, and a suite exit 2 was reported as FAIL (1). Both are
now CANNOT DETERMINE (exit 2), exactly like `CM-LABEL-SYNC-CORE` / `-RENDER`. So:

- **exit 2 is not a pass and not a failure** — the structural half may be fine while behaviour is unproven;
- **`--structural-only` still exits 0**, but the banner says so in capitals. Do not quote a `--structural-only`
  green as behavioural proof.

## Edge cases
- **Garbage-stdin silence is the behavioural core.** A hook that exits 0 but prints a warning fails, because a
  noisy hook corrupts the very label stream it maintains.
- **The auto-wiring must be non-destructive by default.** `LABEL_SYNC_AUTOWIRE` existing is not enough — the
  default must be dry-run, since this runs unattended on every constitution pull.
- **`--structural-only` is an explicit, labelled narrowing**, never an implicit fallback. A missing `go` is exit
  2, not a structural-only pass.
- **Honest scope (§11.4.6).** A full PASS proves presence, parse-cleanliness, fail-soft behaviour on garbage
  input on THIS host, and the hermetic suite. It does not prove the hooks behave correctly inside a real agent
  session with real event payloads — that is the `UNCONFIRMED` token the docs are required to carry.

## Internal behaviour
Parses `--root` / `--structural-only` / `--quiet`, guards the root (exit 2), then runs the structural checks
(a)–(f) by file inspection and token greps. It then feeds garbage stdin to each event hook and asserts exit 0
with empty output (`fail=1` otherwise). Unless `--structural-only`, it resolves `jq`/`git`/`go` (or
`LS_TEST_BIN`); absence or a suite exit 2 sets `undet=1`. Exit precedence: `fail` → 1, then `undet` → 2, then
`structural` → 0 with the labelled banner, else 0.

## Related scripts
- `scripts/hooks/test_label_sync_hooks.sh` — the hermetic behavioural suite.
- `scripts/label-sync/install_label_sync.sh` — the installer whose wiring (f) asserts.
- `scripts/hooks/post_update_hook.sh` — the §11.4.164 pull-time seam.
- `scripts/gates/cm_label_sync_hooks_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/cm_label_sync_adapters.sh`, `cm_label_sync_mcp.sh`, `cm_label_sync_render.sh` — the sibling
  label-sync gates, which share the CANNOT-DETERMINE convention.

## Last verified
2026-12-04 — the structural/behavioural/runtime split, the CANNOT-DETERMINE correction, flags and exit contract
read from `scripts/gates/cm_label_sync_hooks.sh` (161 lines) in this worktree.
