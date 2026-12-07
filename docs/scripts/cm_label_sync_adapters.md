# cm_label_sync_adapters.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [Structural (always; fixture-mutation-tested)](#structural-always-fixture-mutation-tested)
  - [Runtime (skipped by `--structural-only`; honest SKIP when `jq`/`python3` absent)](#runtime-skipped-by---structural-only-honest-skip-when-jqpython3-absent)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-LABEL-SYNC-ADAPTERS` for the **§11.4.182** label-sync CLI-agent adapters (`scripts/label-sync/adapters/`).

The adapters push the work-stream label into each CLI agent's own configuration. The gate asserts the adapters
are present, **documented honestly**, and genuinely working — and the honesty half is the load-bearing one,
because an adapter that claims `TESTED` without evidence is the exact bluff class this family exists to catch.

### Structural (always; fixture-mutation-tested)

| Id | Asserts |
| --- | --- |
| (a) | every adapter file exists; every `*.sh` is executable and carries a §11.4.18 header (`Purpose:` / `Usage:` / `Exit`) |
| (b) | `docs/label-sync/ADAPTERS.md` exists and, for **each** agent in `{kimi, opencode, crush, aider, codex, gemini, qwen, cursor}`, carries a capability row using the closed vocabulary `TESTED` \| `SCHEMA-ONLY` \| `UNCONFIRMED` |
| (c) | **anti-bluff:** every row claiming `TESTED` **names its evidence script** (`test_real_agents.sh` or `test_adapters.sh`); every `UNCONFIRMED` row names the guaranteed fallback `label-agent-run.sh` |
| (d) | `install_adapters.sh` defaults to `mode=dry-run`, and `_edit_config.py` backs up before writing (`label-sync.bak`) |

### Runtime (skipped by `--structural-only`; honest SKIP when `jq`/`python3` absent)

| Id | Asserts |
| --- | --- |
| (e) | `adapters/tests/test_adapters.sh` (hermetic suite) exits 0 |
| (f) | `install_adapters.sh --home <tmp>` default run **writes nothing** |
| (g) | with `--real`: `adapters/tests/test_real_agents.sh` exits 0 — heavy; it starts the installed agents in sandboxes, so run it alone, `nice`d |

## Prerequisites
- `bash`, `grep`.
- `jq`, `python3` (+ PyYAML) and a `labelctl` build for the runtime checks.
- `CONSTITUTION_ROOT` env override for `--root` (the argument wins).

## Usage examples
```bash
# the standard invocation
bash scripts/gates/cm_label_sync_adapters.sh

# structural assertions only — no hermetic test run, no agent processes
bash scripts/gates/cm_label_sync_adapters.sh --structural-only

# include the heavy real-agent suite (run this alone, niced)
nice -n 10 bash scripts/gates/cm_label_sync_adapters.sh --real

# PASS lines suppressed
bash scripts/gates/cm_label_sync_adapters.sh --quiet
```
Flags: `--root <dir>`, `--structural-only`, `--real`, `--quiet`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every structural check passed, and every runtime check that ran passed (honest SKIPs do not fail the gate). |
| `1` | At least one check FAILed — a missing/undocumented/inadequate adapter, a dishonest capability row, a non-dry-run default, or a failing runtime suite. |
| `2` | Usage error — unknown argument, or the constitution root was not found. |

There is **no BLIND exit**; the honest-absence path here is a **SKIP** on the runtime checks when `jq`/`python3`
are absent. **A SKIP is not a PASS**: `--structural-only`, or a host without `jq`, means the hermetic suite and
the dry-run-writes-nothing check never ran, so the adapters' *behaviour* is unproven on that run. Read the
per-check lines, not just the exit code.

## Edge cases
- **`--real` starts sandboxed agent processes** and kills them by pid. It poisons `HOME` for the runtime checks
  and uses temp dirs removed on exit. Do not run it in parallel with other agent tooling on the same host.
- **The capability vocabulary is closed and three-valued.** A row saying "works" or "supported" fails; the
  point is that `SCHEMA-ONLY` (the config shape is understood but not exercised) and `UNCONFIRMED` (nobody has
  run it) are honest, distinguishable states.
- **A `TESTED` claim must name its evidence script.** That is what makes the claim falsifiable — you can go and
  read the test.
- **An `UNCONFIRMED` row must name the fallback**, so a reader knows what actually happens for that agent today.
- **Requiring all eight agents** means adding a new agent to the adapter set requires a documentation row in the
  same change.
- **Honest scope (§11.4.6).** The hermetic suite proves the adapter logic against fixtures; `--real` is what
  touches real agents, and it is heavy and opt-in for that reason.

## Internal behaviour
Parses the four flags, resolves `root` (exit 2 if absent), then runs the structural checks (a)–(d) by
inspecting files and grepping the adapters doc row-by-row against the closed vocabulary plus the evidence/fallback
requirements. Unless `--structural-only`, it then runs the hermetic suite, asserts the dry-run run writes nothing
under a poisoned `HOME` temp dir, and — with `--real` — the real-agent suite. Failures accumulate into `fail`;
exit 1 on any, else 0.

## Related scripts
- `scripts/label-sync/install_adapters.sh` — the installer whose `dry-run` default is asserted.
- `scripts/label-sync/adapters/_edit_config.py` — the config editor whose backup discipline is asserted.
- `docs/label-sync/ADAPTERS.md` — the capability matrix under assertion.
- `scripts/gates/cm_label_sync_adapters_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/gates/cm_label_sync_hooks.sh`, `cm_label_sync_mcp.sh`, `cm_label_sync_render.sh` — the sibling
  label-sync gates.

## Last verified
2026-12-04 — the seven checks, the closed capability vocabulary, the anti-bluff evidence requirement, flags and
exit contract read from `scripts/gates/cm_label_sync_adapters.sh` (128 lines) in this worktree.
