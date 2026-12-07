# cm_decisions_override_valid.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-DECISIONS-OVERRIDE-VALID` for the decisions wizard, covering **§11.4.35** (canonical-root inheritance) and
**§11.4.279–§11.4.286** (the decision layer).

A project's local decision overrides in `.constitution/decisions.yml` must **inherit from the constitution and
never weaken it**. This gate asserts:

- the key set is **closed** — an unknown key is refused;
- **locked** rules are kept as-is or tightened, never relaxed;
- no **contradictions** between keys;
- no **secret-like values** (§11.4.10);
- an **edit outside the wizard** is detected via the sha sidecar (provenance only);
- the **managed blocks** in `CLAUDE.md` / `AGENTS.md` / `GEMINI.md` / `QWEN.md` match the file exactly — a
  drifted or missing block is a FAIL.

The gate re-implements nothing: it calls the wizard's own `--check`. Before trusting that answer it runs the
same wizard on built-in **golden-good** and **golden-bad** fixtures as control needles (§11.4.273). If the
instrument cannot tell them apart, the result is **BLIND**, never PASS — a wizard that says "fine" to
everything cannot certify anything.

## Prerequisites
- `bash`, `python3`, PyYAML.
- The decisions wizard at `scripts/decisions/constitution_decisions.sh`, or `DECISIONS_CLI` pointing at it.
  It must be executable and support `--check`.
- Read-only on the project; fixtures live in a `mktemp -d` removed with `safe_rm_rf`.

## Usage examples
```bash
# audit the current directory
bash scripts/gates/cm_decisions_override_valid.sh

# audit a specific project root
bash scripts/gates/cm_decisions_override_valid.sh --root /path/to/project

# point at a different wizard build (how a mutation test isolates itself)
DECISIONS_CLI=/tmp/mutant/constitution_decisions.sh bash scripts/gates/cm_decisions_override_valid.sh
```
Flags: `--root <dir>` (default: current directory), `-h|--help`. Env: `DECISIONS_CLI`.

`DECISIONS_CLI` is a **verdict-affecting ambient override**, so it is honoured only through the guarded
`cm_gate_env_set` path: under `HELIX_TEST_MODE=1` (with a temp path) it applies; otherwise it is ignored with a
"fail closed" note. If your override appears to have no effect, that guard, not the wizard, is why.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — the wizard's `--check` returned 0. |
| `1` | **FAIL** — the wizard returned 4 (drift, contradiction, weakened lock, secret-like value, stale or missing managed block). Also used for a stale managed block with no override file. |
| `2` | **BLIND** — the wizard is missing or non-executable, `mktemp` failed, a control needle did not produce its expected exit code, or the wizard returned an unexpected code. |
| `3` | **SKIP** — no `.constitution/decisions.yml` **and** no managed block in `--root`; nothing to audit. |
| `64` | Usage error — unknown argument. |

The BLIND/FAIL line is the load-bearing distinction: **a FAIL is a decision-file defect you must fix; a BLIND
is a broken instrument** — the wizard, a fixture, or the environment — and it means the project's decisions were
never actually judged. Because the control needles run *before* the real audit, a BLIND here is usually telling
you the wizard is damaged, not that the project is.

## Edge cases
- **A drifted or missing managed block is a FAIL, not a SKIP.** The gate is explicit about this: a stale
  managed block with **no** override file still exits 1. The block claims to mirror a file that no longer
  exists.
- **The SKIP requires both absences.** An override file with no managed block is audited (and normally fails);
  a managed block with no override file fails. Only "neither present" is SKIP.
- **Control needles are the point, not a nicety.** The `bad_drift` and `bad_orphan` fixtures must both return
  exit **4**. If either returns something else, the gate reports BLIND rather than running the real audit —
  because a wizard with a broken classifier produces confident, wrong answers.
- **`HELIX_TEST_MODE` gating.** Ambient overrides are refused outside test mode (see above). This is
  §11.4.201(6)-(8): a verdict-affecting environment variable that anyone can set is a bypass.
- **Git-environment hermeticity.** The gate unsets the caller's repository-locating `GIT_*` variables before it
  runs, so a wizard invoked from inside a git hook cannot be steered at the wrong repository.
- **Honest scope (§11.4.6).** A PASS proves the wizard's own closed-key/lock/contradiction/secret rules are
  satisfied. It does not prove the decisions are *good* — only that they do not weaken the constitution.

## Internal behaviour
Sources `gate_env_override.sh` (or falls back to a fail-closed stub), resolves the wizard, guards its
executability (BLIND 2), creates a `mktemp -d`, then runs the control needles — good fixture, `bad_drift`,
`bad_orphan`, each asserted against an exact expected exit code. Any mismatch is BLIND (2). Only then does it
run `--check` on `--root` and map 0 → PASS, 4 → FAIL, anything else → BLIND. The SKIP decision is made from the
presence of the override file and of a managed block.

## Related scripts
- `scripts/decisions/constitution_decisions.sh` — the wizard whose `--check` this gate drives.
- `scripts/lib/gate_env_override.sh` — the ambient-override guard.
- `scripts/lib/safe_rm.sh` — sandbox teardown.
- `scripts/gates/cm_decisions_override_valid_mutation_test.sh` — the paired §1.1 mutation test; it mutates a
  wizard copy via `DECISIONS_CLI` and proves the gate can refuse.
- `scripts/gates/cm_decisions_wizard_safety.sh` — the sibling gate proving the wizard writes only its own files.

## Last verified
2026-12-04 — assertions, flag/env surface, control-needle discipline and the five-value exit contract read
from `scripts/gates/cm_decisions_override_valid.sh` (85 lines) in this worktree.
