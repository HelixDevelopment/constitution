# con100_env_gap_skip_not_fail_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:06:47Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Assertions](#assertions)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Exit codes](#exit-codes)
- [Related scripts](#related-scripts)
- [Cross-references](#cross-references)

## Overview

A **LIVE regression guard** for CON-100. `scripts/fastcycle/tests/test_host_attribute_red.sh`
FAILED on a host where the `btrfs` binary is not installed: the attribute needle
cannot run there, so the test reported a **missing instrument as a product defect**
— three `FAIL` lines reading `btrfs_binary_unavailable`, `SUMMARY pass=1 fail=3`,
exit 1.

The fix classifies that shape as an **environment gap** and ends the run with the
runner's SKIP status: exit 77 and a final `SKIP reason=hardware_not_present`.

The defect is a property of a **real test process on a real host**, so this guard
observes exactly that: it runs the deployed artifact as a real `bash` process and
reads that process's exit status and its own verdict lines. Nothing is inferred from
source text — the same bytes read as an ordinary `bad "..."` call either way, and
only a live run says whether the run ended as a FAIL or as a SKIP.

## Prerequisites

- `bash` 4.3+, `mktemp`, `grep`, `sha256sum`.
- `scripts/lib/safe_rm.sh` — the station is removed through `safe_rm_rf`
  (§11.4.287); its absence is an environment refusal (exit 2).
- The repository's own `scripts/fastcycle/` support tree (`host/`, `lib/`,
  `tests/lib/` and the needles it needs). That tree is a **dependency**, not the
  subject.
- A host on which `btrfs` is **not** installed and the needle volume is not btrfs —
  the precondition of the defect. The guard refuses (exit 2) when the precondition
  does not hold, because a run without it proves nothing (§11.4.199).

## Usage examples

```bash
# against this repository's own test
bash scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh

# against the bytes a live deployment target installed
bash scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh \
    --artifact /tmp/custody-deploy-100/scripts/fastcycle/tests/test_host_attribute_red.sh

# the pre-fix artifact must FAIL (the guard's RED polarity)
bash scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh \
    --artifact <(git show <con100-fix>^:scripts/fastcycle/tests/test_host_attribute_red.sh)
```

## Assertions

| Case | What it observes |
| --- | --- |
| A1 | The deployed bytes are the bytes under test — the station copy's sha256 equals the artifact's (§11.4.115(F) fingerprint). |
| A2 | **Positive needle**: the test really *executed* its assertions in the station (it is not silently inert). |
| A3 | The defect itself: **no assertion FAILs because the instrument is missing**. |
| A4 | The run **ends** as an honest SKIP with a code from the closed §11.4.69 set (`hardware_not_present`), exit 77. |
| A5 | **Negative control**: the classifier is not blanket — the test's own self-check that must still fail, still fails. |

## Edge cases

- **Host has `btrfs`** (or the needle volume is btrfs) → the defect precondition is
  absent, so the guard refuses with exit 2 rather than reporting a hollow PASS.
- **Artifact absent or unreadable** → exit 2.
- **`scripts/fastcycle/` support tree missing** → exit 2; the artifact resolves its
  support tree from its own location (`FC_ROOT/../../..`), so the station must carry
  a real tree beside it.
- **`scripts/lib/safe_rm.sh` missing** → exit 2 (§11.4.287).

## Internal behaviour

The guard creates one `mktemp` station and lays out
`<station>/scripts/fastcycle/tests/` holding the artifact **byte-identically**
(sha256 verified), beside a copy of the repository's own `scripts/fastcycle/` tree.
It then runs the artifact as a real process, capturing its stdout, stderr and exit
status. Every verdict-bearing line carries its own assertion id so the harness can
compare verdict signatures across iterations (§11.4.50).

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | The deployed test skipped the environment gap instead of failing it. |
| 1 | It still failed the environment gap — the defect. |
| 2 | Environment or usage error (precondition absent, artifact or support tree missing, delete helper missing). Never a PASS. |

## Related scripts

- `scripts/fastcycle/tests/test_host_attribute_red.sh` — the test under test.
- `scripts/custody/probes/live_artifact_target.py` — supplies the deployed bytes.
- `scripts/custody/record_custody_pairs.sh` — records the custody pair.

## Cross-references

CON-100; §11.4.69 (closed SKIP reason set — `hardware_not_present`), §11.4.3
(SKIP-with-reason), §11.4.199 (the exact reproduction sequence and its
precondition), §11.4.201(1) (the classifier must not be a blanket refuser),
§11.4.115(F)/§11.4.50 (fingerprint-bound, deterministic verdicts), §11.4.292
(reproduce first), §11.4.287 (guarded delete).

**Last verified:** 2026-12-06 — `bash scripts/custody/guards/con100_env_gap_skip_not_fail_live.sh`
prints `VERDICT: PASS` (A1–A5 all PASS) on a host without `btrfs`.
