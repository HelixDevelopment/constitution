# test_consumer_enumerate_red.sh

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-06T19:28:06Z |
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

The T166 RED test for `consumers/enumerate.sh` — SpecKit-004, Phase 10 / User Story 8, plan T-G03, FR-024,
SC-010. Contract: `contracts/consumer-audit-and-migration.md` **CA-001 (sources) … CA-005 (re-run
determinism)**; the header states it invents no new CLI contract because the contract file already fixes the
tool's invocation, sources, needles, exit codes and RED fixture set.

Three claims, one per section:

- **(A)** the tool is absent today (`scripts/fastcycle/consumers/` held only `.gitkeep` at authoring time).
- **(B)** the mechanism the real tool will rely on — a direct `gh api repos/<org>/<repo>/contents/constitution`
  probe keyed on `type == "submodule"` — is sound **on this host**, proven by real `gh api` calls against a
  known-present and a known-absent project. The section also proves **live** that GitHub code search (a
  candidate source that CA-002/DEC-24 **rejects**) genuinely undercounts, "rather than trusted from a
  snapshot".
- **(C)** the tool, once T-G03 lands, produces what CA-001..CA-005 predict against
  `fixtures/consumer_enumerate/`.

Two named needles give the suite its shape: the **control needle** `HelixDevelopment/ota` must appear, and the
**negative control** `vasic-digital/design_system` must **not** — a project that is *not* a consumer being
listed is the failure mode this suite exists to catch.

## Prerequisites

- `/bin/bash` (the suite uses process substitution `<(...)`, so its shebang declares bash per
  §11.4.67 clause 4 — before 2026-12-06 it declared `#!/bin/sh` while being bash-only, and
  `tests/run_all.sh` derives the interpreter from the shebang, so it was rejected at PARSE time), `python3`,
  `git`, `mktemp`.
- **A live, authenticated GitHub state.** Section B runs real `gh api` / `gh search code`, so the suite depends
  on network, credentials and rate limit. It is not hermetic by design — the header defends this with §11.4.273
  ("the path is part of the instrument").
- `fixtures/consumer_enumerate/` fixtures, and a `--config` file the suite writes into its scratch `$WORK`.
- `jq` if present (used to canonicalise JSON for the CA-005 re-run comparison); otherwise the file falls back to
  a `python3` sort-and-dump — so the determinism check works either way, with a different comparison body.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_consumer_enumerate_red.sh
```

```bash
# the invocation the suite performs, once the tool exists
python3 scripts/fastcycle/consumers/enumerate.sh --config cfg.json --out consumers.json
```

No flags, no environment variables of its own. The fake-`gh` cases prepend a `mktemp -d` directory onto `PATH`
rather than touching the real `gh`/`glab`.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check held: `== Summary: ok N / NOT ok 0 ==`. |
| `1` | Any `FAIL` recorded. On a tree without `enumerate.sh` the tool-invocation checks cannot run, so `1` is the expected RED result. |

**The asserted SUT code `5` is this suite's most important detail, and it is not in C-001.** Three cases
require `enumerate.sh` to exit **`5`** ("partial enumeration") when a `gh`/`glab` probe fails for any reason
other than a genuine HTTP 404 — simulated auth failure, rate limit, network error:

| Case | Fixture |
| --- | --- |
| `D1 B1` | fake `gh` **and** `glab` that both print `HTTP 401` and exit `1` |
| `D4 R2-I5(c)` | a `gh` that succeeds at the org repo-list but fails the per-repo `contents/constitution` probe |
| `D3b R3 finding 10` (the opposite polarity) | a per-repo 404 on a real non-consumer is a **normal negative** — exit `0`, no `github_degraded` entry |

Read that pair together: `5` means "the sources were not fully reachable", `0` means "everything reachable and
the answer is genuinely not-a-consumer". Collapsing them into one code is exactly the reviewer reproduction
("put a fake gh/glab that exits 1 first on PATH") the Round-1 B1 case pins. A caller that only understands
C-001's `0..4` will read `5` as an unknown status.

Also note: `exit 1` is used *inside* the fake-`gh` fixtures (their own failure code) and at line-level guards in
the harness; a grep for `exit 1` in this file finds mostly fixtures, not verdicts.

## Internal behaviour

- A `run_tool` wrapper invokes the tool with `--config`/`--out` and is also used under a prepended `PATH` for the
  fake-`gh` cases — the real `gh`/`glab` are never replaced.
- **C1..C5** assert, in order: the run exits `0` and wrote `consumers.json`; `design_system` is absent (negative
  control); `HelixDevelopment/thready` is present and flagged **single-source** rather than dropped (API-only,
  not local, not code-search); `vasic-digital/helix_design` is classified `text-only-inheritance`; and two
  consecutive runs produce an identical project set (CA-005), compared after sorting by `project_id`.
- Section B self-validates the *mechanism*: a known-present project must probe as `type == "submodule"`, a
  known-absent one must not, and code search must be shown undercounting on live data.
- **D2** goes beyond the exit code: the written document must contain `source_reachability.github_degraded` /
  `gitlab_degraded` entries, i.e. the degradation is *surfaced in the artifact*, not merely signalled by status.
- One case is a **guard-viability** check (§11.4.107(10)): it flips the degraded exit `5` → `0` with nothing in
  the file to catch it, proving the assertion is load-bearing.

## Edge cases

- **The suite is non-hermetic for Section B.** A GitHub outage, an expired token or a rate limit makes the
  mechanism self-checks fail for reasons unrelated to the product — and there is no `2`/`4` distinction to say
  "the instrument was blind".
- **A fake `gh` that exits `1` for a user-account repo** previously produced `exit 0` and was reassigned after
  Round-3 finding 10; the header records that history, so a reader finding the old expectation in an older
  branch is looking at superseded behaviour.
- **Not covered:** GitLab-specific needles are only exercised through the degraded path; there is no positive
  control needle asserting a GitLab-only consumer appears. Code-search undercounting is measured, never asserted
  against a threshold.
- Producer ≠ verifier: this file writes only the RED test and `fixtures/consumer_enumerate/`; it never implements
  `enumerate.sh` (T-G03/T170).

## Related scripts

- `scripts/fastcycle/consumers/enumerate.sh` — the tool under guard (T-G03).
- `test_consumer_audit_red.sh` — consumes this tool's output; its contract has **no** "partial" code, which is
  why the `5` never crosses over.
- `test_consumer_migrate_red.sh` — the third consumer-family suite; same "real mechanism, then real tool"
  structure.
- `docs/scripts/fc_common.md` — C-001 rows this suite departs from by asserting `5`.
