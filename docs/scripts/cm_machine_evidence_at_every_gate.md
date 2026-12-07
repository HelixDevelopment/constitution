# cm_machine_evidence_at_every_gate.sh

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
`CM-MACHINE-EVIDENCE-AT-EVERY-GATE` for **§11.4.262(A)(B)(E)** — every gate-verdict claim must cite a
machine-created, machine-verifiable evidence artefact, bound to a specific §11.4.108 layer and
content-addressed so it cannot silently go stale or be tampered with.

§11.4.262 mandates *"every claim of works/passes/verified cites captured machine-derived machine-verifiable
evidence … cited by path + sha256 + timestamp (§11.4.207 content-addressed)"* and binds every such claim to
**one** of the closed §11.4.108 layers — *"higher layer citing lower layer only = §11.4.226 wrong-layer
violation"*.

The gate reads a **consumer-owned manifest** of declared gate-verdict evidence rows (DATA per §11.4.28 /
§11.4.35 — the gate itself carries **no** project literal) and, for **each** row, checks four things:

| Id | Asserts |
| --- | --- |
| (1) | the declared layer is a member of the **closed** §11.4.108 set — `SOURCE`, `ARTIFACT`, `RUNTIME_ON_CLEAN_TARGET`, `USER_VISIBLE` |
| (2) | the declared evidence file **exists** |
| (3) | the evidence file is **non-empty** — a zero-byte "evidence" file is the canonical presence-without-content bluff §11.4.262 forbids |
| (4) | the file's **real `sha256` matches** the manifest's declared `sha256` — the §11.4.207 content-addressed check |

(4) is the one that carries real weight: a mismatch means the evidence has gone **STALE** (regenerated since the
verdict was recorded) or **TAMPERED** (edited after the fact). Either invalidates the cited claim, because the
bytes on disk are no longer the bytes the verdict was made against.

## Prerequisites
- `bash`, `sha256sum`, `grep`.
- A manifest at `--manifest` declaring, per row, a layer, an evidence path and its sha256.

## Usage examples
```bash
# the standard invocation, root = $CONSUMER_ROOT or "."
bash scripts/gates/cm_machine_evidence_at_every_gate.sh

# explicit project root
bash scripts/gates/cm_machine_evidence_at_every_gate.sh --root /path/to/project

# a non-default evidence manifest
bash scripts/gates/cm_machine_evidence_at_every_gate.sh --root . \
  --manifest docs/evidence/GATE_EVIDENCE.tsv
```
Flags: `--root <dir>`, `--manifest <path>`, `-h|--help`.

## Exit codes
| Code | Meaning |
| --- | --- |
| `0` | Every declared row's layer is closed-set, its evidence file exists, is non-empty, and its sha256 matches. |
| `1` | At least one row FAILed — bad layer, missing file, empty file, or hash mismatch. |
| `2` | **BLIND** — the project root could not be read. |

BLIND and FAIL separate cleanly here: **exit 1 with `sha256` in the message means the evidence no longer matches
its recorded hash** — regenerate the verdict against the current artefact, do not "fix" the manifest's hash to
match (that would launder a stale claim into a fresh-looking one). **Exit 2 means the gate could not look at
all.**

## Edge cases
- **Never edit the declared hash to make this gate pass.** The only correct remedy for a mismatch is to re-run
  the analyzer and record a new verdict, because the §11.4.262 claim was about the *old* bytes.
- **Zero-byte evidence is a hard FAIL**, not a warning. A file that exists proves nothing (the §11.4.38
  presence-vs-non-degeneracy distinction) — which is why (3) is a separate check from (2).
- **The layer must be one of four.** A fifth invented layer name fails, because §11.4.108's layering is what
  makes the wrong-layer violation (§11.4.226) detectable at all.
- **Row count matters.** A manifest with zero rows passes vacuously; confirm the declared count before quoting
  the verdict as coverage.
- **Honest scope (§11.4.6).** This gate proves the **cited artefact** exists, is non-empty and is byte-identical
  to what was recorded at verdict time. It does **not** re-run the analyzer that produced the evidence, and does
  **not** itself judge whether the evidence content genuinely supports a PASS — that judgement is the analyzer's
  own job, self-validated per `cm_evidence_analyzer_self_validated.sh` (§11.4.107(10)).

## Internal behaviour
Resolves `root` (BLIND 2), reads the manifest, and per row validates the layer against the closed four-member
set, then checks existence, non-emptiness, and a real `sha256sum` comparison against the declared hash —
short-circuiting each row after its first failure and printing an OK/FAIL line naming the row. Exit 1 on any
failure, else 0. Read-only.

## Related scripts
- `scripts/gates/cm_machine_evidence_at_every_gate_mutation_test.sh` — the paired §1.1 mutation test; it
  truncates evidence to zero bytes and edits it after recording, and proves both flip the gate to exit 1.
- `scripts/gates/cm_evidence_analyzer_self_validated.sh` — the sibling proving each analyzer is itself
  golden-good / golden-bad / negative-control validated.
- `scripts/gates/cm_ledger_row_typed_from_closed_vocabulary.sh` — the claim-ledger typing sibling.

## Last verified
2026-12-04 — the four checks, the closed layer set, the honest boundary, flags and exit contract read from
`scripts/gates/cm_machine_evidence_at_every_gate.sh` (181 lines) in this worktree.
