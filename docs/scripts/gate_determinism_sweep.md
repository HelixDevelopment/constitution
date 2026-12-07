# gate_determinism_sweep.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T19:00:00Z |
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

`gate_determinism_sweep.py` runs `fc_common.py determinism-check` across a **configured set of gate
commands** and aggregates one verdict per gate.

It exists to answer FR-021 directly: *"Given the same repository state, the recursive verification and
every gate MUST return byte-identical output on two consecutive runs."* One gate at a time, that is easy
to check and easy to forget. Sweeping the whole set on demand is what turns the requirement into something
that can be reported.

It is a **thin aggregator**: the determinism judgement itself belongs to `fc_common.py`, which runs each
command twice, compares `body_hash` and return code, and applies the legitimacy rules. This tool supplies
the gate list and reduces N per-gate outcomes into one report — it does not re-implement the comparison
(§11.4.227 extend-don't-duplicate).

## Prerequisites

- `python3`.
- `scripts/fastcycle/lib/fc_common.py` reachable (it supplies `determinism-check`).
- A gates configuration YAML with a **top-level `gates` key**. A config lacking it is refused with exit
  `2` rather than guessed at (§11.4.6).
- The commands must be runnable on this host.
- No environment variables are read.

## Usage examples

```bash
# sweep every configured gate
python3 scripts/fastcycle/verify/gate_determinism_sweep.py \
  --config gates.yaml --out determinism-report.json
```

## Exit codes

The mapping folds `fc_common.py`'s `determinism-check` codes into a per-gate verdict (C-001):

| Code | Meaning |
| --- | --- |
| `0` | **DETERMINISTIC** — every swept gate produced byte-identical output on two runs. |
| `1` | **NONDETERMINISTIC** — at least one gate's `body_hash` or return code differed between runs. |
| `2` | Usage/config error — including a config without a top-level `gates` key (fail closed, never guessed). |
| `3` / `4` | **BLIND** — a gate's command self-test failed (`3`) or no honest verdict was possible (`4`). |

Per gate, the fold is: `0` (stable) → `DETERMINISTIC`; `1` (hash/rc mismatch) → `NONDETERMINISTIC`; `3`
(command self-test failed) or `4` (no honest verdict) → `BLIND`.

**BLIND is not a pass.** A gate that could not be judged leaves the sweep without an answer for that gate,
and reporting the whole sweep as deterministic would be exactly the bluff the requirement exists to
prevent.

## Edge cases

- **A config with no top-level `gates` key.** Exit `2`. Guessing the gate list would sweep something other
  than what the caller intended.
- **A gate command that is missing.** Cannot be run twice → BLIND for that gate, never DETERMINISTIC.
- **A gate that crashes identically twice.** Two identical crashes are **not** determinism:
  `fc_common.py` collapses non-verdict exit codes (`2`, `4`, `5`, `70`, `128+`, signal death, non-JSON
  output) to `4`, so this sweep reports BLIND rather than agreement.
- **A gate containing an embedded timestamp.** Its `body_hash` would differ every run. FR-021's remedy is
  to move the timestamp out of the canonical body — the gate needs fixing, not the sweep tolerating it.
- **LLM-produced artefacts inside a gate.** DEC-16: they are replayed from their recorded outputs, so the
  run is comparable. A gate that re-invokes a model is legitimately nondeterministic.
- **An empty gate list.** Nothing swept; do not read the absence of findings as evidence of determinism.

## Internal behaviour

1. Parses arguments; a config without `gates` fails closed with `2`.
2. For each configured gate, invokes `lib/fc_common.py determinism-check -- <gate command>`, which runs it
   twice in a reaped, time-bounded scope and compares `(body_hash, rc)`.
3. Folds each gate's code into `DETERMINISTIC` / `NONDETERMINISTIC` / `BLIND`.
4. Aggregates one report per gate and writes `--out`.
5. Exits with the aggregate code.

## Related scripts

**Calls** `scripts/fastcycle/lib/fc_common.py` (`determinism-check`).

**Sibling of** `scripts/fastcycle/verify/repo_verify.py` — the same determinism requirement applied to the
recursive repository verifier itself. Together they cover both halves of plan.md T-G07.

**Guarded by** `scripts/fastcycle/tests/test_gate_determinism_red.sh` (T155).

Plan/anchors: `plan.md` T-G07, `tasks.md` T160, FR-021, DEC-16, C-001.

**Scope note:** T160's *full* scope — running `repo_verify.py` and every new gate from US1–US6 twice and
comparing `body_hash` — is a larger follow-on activity than this tool attempts. This tool sweeps an
explicitly configured gate set.

See also `docs/scripts/repo_verify.py.md` and `docs/scripts/fc_common.py.md`.

## Last verified

2026-12-04 — `python3 -c "import ast;ast.parse(open('scripts/fastcycle/verify/gate_determinism_sweep.py').read())"`
→ exit `0`. `python3 scripts/fastcycle/verify/gate_determinism_sweep.py` with no arguments exits `2`
(required `--config` and `--out` absent).
