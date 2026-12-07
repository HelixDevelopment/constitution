# verify_issues_sync.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T17:48:16Z |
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

The **read-only verifier** of the workable-items Issues mirror (§11.4.300(E)).

Run it when: you need to know whether the tracker mirror actually matches the database — in CI, in a release gate, or
before closing work that claimed to be synced. It writes nothing: no tracker write, no DB write.

**Difference from `issue_sync.sh verify`:** functionally the same verdict, but this entry point is the one that
advertises the verifier contract (including `--prove-failure`) and is what
`scripts/issues_sync_pipeline.sh verify` wraps. Use this one when verifying; use `issue_sync.sh` when you need the
other subcommands.

**Default OFF.** With no config, or `enabled: false`, it prints `disabled (default OFF): nothing to do` and exits `0`.
The mechanism being off is a legitimate `0` — there is nothing to be out of sync with.

## Prerequisites

- `bash`, `python3`, **PyYAML**.
- A config file: `--config F`, default `.workable-items-sync.yaml`.
- A workable-items database: `--db F`, default `docs/workable_items.db`.
- `--owner-repo HOST/OWNER/REPO` — the repository owning the items in this DB.
- Tokens, read **by variable NAME** from the environment or a `0600 ~/api_keys.sh` (parsed, never sourced), never
  printed.
- Read access only. No permissions to write anything, anywhere, are needed or used.

## Usage examples

```bash
# Verify (read-only). On the shipped default: "disabled (default OFF): nothing to do", exit 0
bash scripts/verify_issues_sync.sh --owner-repo github/Org/Repo

# Explicit config and DB
bash scripts/verify_issues_sync.sh --config .workable-items-sync.yaml \
  --db docs/workable_items.db --owner-repo github/Org/Repo \
  --target github/Org/Repo --target gitlab/Org/Repo

# Prove the verifier's own refusals fire (paired mutations over an in-memory tracker double)
bash scripts/verify_issues_sync.sh --prove-failure
```

What you should see: a verdict and, on drift, the **item ids and trackers** that disagree — named, not counted. On
`2`, the specific undeterminable cause (no token, unreachable host, unverified capability, undetermined visibility,
redaction hard stop, quota).

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every enabled leg matches the DB — **also** when the mechanism is disabled (the default OFF state) |
| `1` | **Drift** — item ids and trackers are named |
| `2` | **Cannot determine** — no token, host unreachable, capability unverified, visibility undetermined, redaction hard stop, quota. **Never a pass.** |

**Precedence: `1` over `2` over `0`.** Two legs disagreeing and a third being unreachable is a `1`, not a `2` — real
drift outranks an unknown.

## Edge cases

- **Disabled mechanism** → `0` with `disabled (default OFF): nothing to do`. This is not "verified in sync"; it is
  "there is nothing enabled to verify". Read the message, not only the code.
- **Missing token** → `2`, never `0`. Absence of a token means the leg cannot be compared, and "cannot compare" is
  never reported as "matches".
- **One leg unreachable, another drifted** → `1` (drift wins).
- **Redaction hard stop** → `2`. The verifier will not compare text it cannot clear.
- **Quota exceeded** → `2`, so a rate-limited check cannot masquerade as a green one.
- **`--prove-failure`** runs paired mutations over an **in-memory tracker double**. That proves the *logic*, not the
  host — it is not host evidence (§11.4.289), and should not be cited as proof that a live mirror is in sync.
- **It never repairs.** There is no `--fix` and no automatic apply. Drift is reported for a human or for `apply` to
  address deliberately.

## Internal behaviour

1. `set -u`.
2. Resolve `HERE`; prepend it to `PYTHONPATH`.
3. If `$1` is `--prove-failure`, `exec python3 -W ignore -m issue_sync.prove_failure`.
4. Otherwise `exec python3 -W ignore -m issue_sync.cli verify "$@"` — i.e. the `verify` subcommand of the same CLI
   `issue_sync.sh` exposes, with the verifier's own exit contract layered on top.

The 13-line script adds nothing else: no argument parsing of its own (unknown arguments reach the CLI), no writes, no
temp files.

## Related scripts

- `scripts/issue_sync.sh` — the engine CLI (`plan|apply|verify|status|reconcile|pull`). `docs/scripts/issue_sync.md`.
- `scripts/issues_sync_pipeline.sh` — the facade; its `verify` leg wraps this script's semantics, and its `run` leg
  composes doctor + verify. `docs/scripts/issues_sync_pipeline.md`.
- `scripts/issue_sync/prove_failure.py` — what `--prove-failure` runs.
- `scripts/issue_sync/` — the rest of the package (`cli`, `engine`, `inbound`, `adapters/`, `redact`, `visibility`, …).
- §11.4.300(E) (the verifier), §11.4.201 (exit `2` is never a pass), §11.4.135 (verdict coverage).

## Last verified

2026-12-04 — `bash -n` clean, and the shipped-default path executed for real (read-only, writes nothing):

```bash
$ bash -n scripts/verify_issues_sync.sh && echo PARSE-OK
PARSE-OK

$ bash scripts/verify_issues_sync.sh; echo "RC=$?"
disabled (default OFF): nothing to do
RC=0
```

To reproduce a non-trivial verdict on a live config, supply `--config`, `--db` and `--owner-repo` for a project that
has the mechanism enabled; a `1` will name the disagreeing item ids and trackers.
