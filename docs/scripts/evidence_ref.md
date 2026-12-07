# evidence_ref.py

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Internal behaviour](#internal-behaviour)
- [Edge cases](#edge-cases)
- [Related scripts](#related-scripts)

## Overview

`evidence_ref.py` lets a later step — often a **resumed** agent — consume a fact an earlier step already
verified, and **re-verify only when something that fact depends on actually changed**. It is the Bazel
action-digest model applied to agent evidence: hash the inputs, compare, and redo the work only on a real
change.

Three subcommands: `create` records a fact with its verifier and input hashes; `consume` answers
`REUSED` / `REVERIFY_REQUIRED` / `STALE_EVIDENCE`; `reverify` runs the verifier and supersedes the record.

The store is the **existing** §11.4.268 evidence chain / §11.4.207 content-addressed store (DEC-29). This
file invents only the record shape that travels through it — no second store.

Contract: `contracts/evidence-reference-reverify.md` ER-000..ER-005. Plan task T-E05.

## Prerequisites

- `python3`, and an executable verifier command for `reverify`.
- `--inputs` paths whose bytes are hashed at `create` time.

## Usage examples

```bash
python3 scripts/fastcycle/context/evidence_ref.py create \
  --fact "gate X passes on fingerprint F" --verifier ./verify-x.sh \
  --inputs src/x.c,logs/x.log --verdict PASS --evidence logs/x.log --out ref.json

python3 scripts/fastcycle/context/evidence_ref.py consume --ref ref.json --out consume.json
python3 scripts/fastcycle/context/evidence_ref.py reverify --ref ref.json --out newref.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | The subcommand reached its verdict (`create` wrote the ref; `consume` answered one of its three states). |
| `1` | A finding — a changed input or changed evidence (see ER-004), i.e. `REVERIFY_REQUIRED` / `STALE_EVIDENCE` territory. |
| `2` | Usage error: unreadable/unparseable ref, missing flags, bad shape. |
| `4` | `BLIND` — the verifier could not run, or produced an error rather than a verdict. **No ref written.** |

The `4` row is the important one: **a verifier that errors is not a verdict.** A failing verifier that exits
"something went wrong" must never be recorded as `FAIL`, because `FAIL` is an assertion about the system and
a verifier crash is an assertion about the instrument.

## Internal behaviour

- **Every path is resolved relative to the directory holding the reference** — not the caller's cwd, and not
  the repo root. For `create` that directory is the one `--out` is written into; for `consume`/`reverify` it
  is the directory containing the `--ref` file. This is defined here (the contract leaves it `UNCONFIRMED`)
  and it is what makes a ref portable inside its own directory tree.
- **Hashes are over input bytes**, so an input edited after `create` produces `REVERIFY_REQUIRED`
  immediately — no mtime heuristic is involved.
- **`reverify` supersedes** rather than mutates: the old ref stays readable, the new one is a separate
  document, so an audit can see the transition.
- `--target <serial>` binds the fact to a device; consuming the same ref for a different target is the
  "unobserved target" case that exits `1` with `changed_components` naming why.

## Edge cases

- **A fact whose only input is a log file** is as strong as the log: if the log is rewritten, the fact is
  stale even though the system may be fine. Prefer hashing the artifact under test.
- **`consume` on a ref whose evidence file was deleted** is `STALE_EVIDENCE`, not `REUSED`.
- **`reverify` when the verifier exits non-zero** — a non-zero exit is a `FAIL` verdict if the verifier's
  contract says so; a verifier *error* (unrunnable, exception) is `4`.
- **Circular references** (a ref listing itself as an input) are a usage error, not a hang.

## Related scripts

- `lib/fc_common.py` — canonical hashing and emit; the `body_hash`/`run_meta` split this record follows.
- `governance_subset.py`, `anchor_citations.py` — sibling context tools that also refuse on unresolved
  instrumentation.
- `scripts/fastcycle/gates/verdict_cache.py` — the same reuse-if-unchanged idea for gate verdicts.
