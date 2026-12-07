# audit.py (fastcycle consumers)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T06:20:00Z |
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

`scripts/fastcycle/consumers/audit.py` audits **consumer projects** — every project that inherits the
constitution — across two subcommands: `audit` writes one `ConsumerAuditReport` per project, and `summary`
rolls those reports plus the migration records and review records into one machine-readable summary.

The rule it enforces (CA-010) is the one that makes the count trustworthy: **exactly one report per project
in `--consumers`, including projects this host cannot reach at all.** An unreachable project gets
`UNMEASURED` fields *with a named `missing_instrument`*, never a silent `0` or `null`. Without that, "we
audited 40 consumers" would be indistinguishable from "we audited the 12 we could reach and counted the rest
as clean".

Contract: `consumer-audit-and-migration.md` CA-010..CA-012. Guard: `tests/test_consumer_audit_red.sh` (T167).

## Prerequisites

- `python3`, `gh` and/or `glab` for the network probes, `sqlite3`-readable tracker state.
- `--consumers` (a `consumers.json`), a `fastcycle.yaml`, and writable `--workdir` / `--out`.
- For `summary`: an `--audits` directory of reports and a `--migrations` directory.

## Usage examples

```bash
python3 scripts/fastcycle/consumers/audit.py audit \
  --config fastcycle.yaml --consumers consumers.json \
  --workdir work/ --out audits/

python3 scripts/fastcycle/consumers/audit.py summary \
  --consumers consumers.json --audits audits/ --migrations migrations/ \
  --reviews archived-reviews/ --out summary.json
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Fully covered: `coverage == 1.0`. |
| `1` | A finding — incomplete coverage, or a report refused because coverage is not trusted. |
| `2` | Usage error: missing/unparseable inputs, bad flags. |

`summary` computes its exit from coverage directly: `sys.exit(0 if coverage == 1.0 else 1)`. There is no
`BLIND` row here because the per-project `UNMEASURED` + `missing_instrument` field carries that information
inside the document instead — a per-project blindness is recorded, not escalated to a whole-run exit.

## Internal behaviour

The **`--reviews` degradation** is the part most likely to be misread:

- Omitting `--reviews` downgrades `review_ref` to **presence-only** verification and **forces**
  `coverage_trusted=false` with `review_ref_verification="presence-only"` in the written summary. This is
  deliberate: a caller that never supplied review records must not be able to read `coverage_trusted=true`
  and conclude the `review_ref` field's presence meant real CA-024 coverage was verified.
- `review_ref_verification="verified"` additionally requires `--reviews` to name a **genuinely existing
  directory** (`os.path.isdir`) — a bare argument string is not verification.
- With **zero migrated records** the field takes a closed **third** value, `"not-applicable"`: there is
  nothing for `--reviews` to have verified either way, so neither "verified" nor "presence-only" is honest.

A second behaviour worth knowing: the summary **refuses** (`coverage_trusted=false`, exit `1`) when the
enumeration behind it was incomplete — an `enumerate.sh` exit `5` means some orgs/repos could not be
enumerated, and the summary propagates that refusal rather than averaging over a partial population.

## Edge cases

- **A consumer whose API probe times out** appears as `UNMEASURED` with an instrument name; it is *in* the
  denominator.
- **`--reviews` pointing at an empty directory** is "verified" territory — the directory exists, so the
  verification ran and found nothing to verify.
- **`summary` with no `--audits` reports** has nothing to roll up; do not read a zero-count summary as a
  clean estate.
- **`review_ref` present but the review record archived elsewhere** — presence-only, which is exactly the
  case the forced `coverage_trusted=false` exists to flag.

## Related scripts

- `_enumerate_impl.py` — the real implementation behind `enumerate.sh`, whose exit `5` this tool reacts to.
- `_layout.py` — resolves where each consumer keeps its constitution, and scrubs ambient git env first.
- `migrate.sh` — produces the migration records `summary` consumes.
