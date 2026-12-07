# cm_issues_sync_pipeline_proof.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T20:59:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
  - [The guarded `DOCS_CHAIN_BIN` (a measured forgery)](#the-guarded-docs_chain_bin-a-measured-forgery)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
`CM-ISSUES-SYNC-PIPELINE-PROOF` for **§11.4.300** (the facade and the inbound C7 rule; section 1.1 paired
mutations).

The gate runs `scripts/issues_sync_pipeline.sh --prove-failure`, which exercises **26 controls + 23 mutations**
over an **in-memory tracker double**, covering the failure shapes that matter for a one-way mirror:

- an outbound leak; inbound instruction-following;
- a silently applied conflict; a printed token; a copied secret;
- a re-imported owned issue; ignored `dry-run`;
- an overwritten reviewed proposal; an unconfined proposal path;
- a tracker edit not classed as a conflict.

It then runs the pipeline unit tests, and — when a `docs_chain` binary is available — asserts that the shipped
`templates/docs_chain/issues-sync.yaml` passes `docs_chain doctor`.

### The guarded `DOCS_CHAIN_BIN` (a measured forgery)
A raw ambient `DOCS_CHAIN_BIN` **used to be honoured**: a fake tool exiting 0 forged the *"doctor passes"* note.
That was measured, not theorised. The read is now routed through `cm_gate_env_set` (`kind=path`), so the value
is honoured only under `HELIX_TEST_MODE=1` with a temp path; an unhonoured value is **announced on stderr**. If
your `DOCS_CHAIN_BIN` seems ignored, read stderr.

Without a `docs_chain` binary the doctor step prints **NOTE** and is **NOT counted as a pass** of that step. The
gate still reports what it actually ran.

## Prerequisites
- `bash`, `python3`, **PyYAML**.
- `scripts/issues_sync_pipeline.sh` supporting `--prove-failure` and `init-context`.
- Optional: `docs_chain` on `PATH` (or a guarded `DOCS_CHAIN_BIN`) for the template-doctor leg.

## Usage examples
```bash
# the standard invocation, root = two levels above the gate
bash scripts/gates/cm_issues_sync_pipeline_proof.sh

# explicit root
bash scripts/gates/cm_issues_sync_pipeline_proof.sh --root /path/to/constitution
```
Flag: `--root <dir>`; anything else exits 2.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | **PASS** — every control held, every mutation was killed, unit tests passed, and (if `docs_chain` was available) the template doctor passed. |
| `1` | **FAIL** — a mutation survived, a unit test failed, or the shipped template is not a valid Docs Chain context. |
| `2` | **BLIND** — `python3` or PyYAML is missing, or an unknown argument was given. |

**A surviving mutation is exit 1, not BLIND** — the instrument worked, the pipeline let something through. That
is a real defect with a real remediation (harden the pipeline). Exit 2 means the gate never got to run the proof
at all. The `docs_chain`-absent case is deliberately NOT a failure and NOT a pass: it prints NOTE, so the note —
not the exit code — tells you that one sub-check was skipped.

## Edge cases
- **The double proves THIS tool's logic only, never a host's behaviour** (§11.4.289). An in-memory tracker double
  is a legitimate unit-level device for a pipeline's own decision logic; it is **not** evidence that a real
  GitHub/GitLab API responds correctly. Live behaviour is a different gate.
- **The forged-tool history is the reason `DOCS_CHAIN_BIN` is guarded.** A tool path that decides a sub-check is
  a verdict-affecting override, and verdict-affecting overrides need the `HELIX_TEST_MODE` fence
  (§11.4.201(6)-(8)).
- **`docs_chain` absent is a NOTE, not a PASS.** Quoting a green exit 0 as "the template doctor validated" would
  be the §11.4.201(6) false-null — check the NOTE text.
- **The gate writes only into a `mktemp -d`** for the `init-context` template leg, cleaned by a trap.
- **Honest scope (§11.4.6).** A PASS proves the pipeline's own control/mutation matrix holds and its template is
  structurally valid. It does not prove any real mirror ran, that credentials exist, or that a tracker accepted a
  write — those stay §11.4.300's runtime obligations and the deferred item-level gate.

## Internal behaviour
Parses `--root`, sources `gate_env_override.sh` (or a fail-closed stub), guards `python3` + PyYAML (BLIND 2), and
runs `--prove-failure` (FAIL 1, printing the last 25 lines). It then runs
`unittest discover -s issue_sync/tests_pipeline` (FAIL 1, last 15 lines). It resolves the guarded
`DOCS_CHAIN_BIN`; when a real executable is available it creates a temp root, runs
`issues_sync_pipeline.sh init-context --write`, then `docs_chain doctor --root <tmp> issues-sync` (FAIL 1 on
non-zero). The PASS line ends with whatever the doctor leg actually did.

## Related scripts
- `scripts/issues_sync_pipeline.sh` — the pipeline and its `--prove-failure` matrix.
- `scripts/gates/cm_issues_sync_pipeline_proof_mutation_test.sh` — the paired §1.1 mutation test.
- `scripts/lib/gate_env_override.sh` — the ambient-override guard that closes the forged-tool hole.
- `scripts/gates/cm_issue_sync_template_default_off.sh` — the template-default-off sibling gate.
- `templates/docs_chain/issues-sync.yaml` — the Docs Chain context validated by the doctor leg.

## Last verified
2026-12-04 — the control/mutation counts, the forged-tool history, the guarded env read, the NOTE semantics and
the exit contract read from `scripts/gates/cm_issues_sync_pipeline_proof.sh` (31 lines) in this worktree.
