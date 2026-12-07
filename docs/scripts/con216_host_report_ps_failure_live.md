# con216_host_report_ps_failure_live.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-08T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

The LIVE regression guard for CON-216. `_read_ulimit_threads()` in
`host_report.py` took the live thread count from
`sh -c 'ps -L --no-headers -U "$(id -ru)" 2>/dev/null | wc -l'`. The exit status
of a pipeline belongs to its LAST command, so a `ps` that failed still produced
`rc 0` with the output `0`: the thread count read as **zero** and
`probe_thread_headroom()` went on to report `thread_headroom` equal to the WHOLE
soft `RLIMIT_NPROC`. A measurement wrung out of a failed instrument is the
§11.4.201(6) false null the item was filed for. The fix runs `ps` directly and
leaves the count `None` when it cannot run, so the probe says
`reason=unmeasured`.

The pre-fix source reads as an ordinary "count the lines" idiom, so the guard
never inspects it: it puts a failing `ps` first on `PATH` and asks the DEPLOYED
module what it measured.

## Prerequisites

- `bash`, `python3` (3.9+), a working `ps` on the inherited `PATH`.
- The deployed module's support tree: `host_report.py` resolves
  `os.path.dirname(__file__)/../lib` and imports `fc_common`, so the live target
  mirrors `scripts/fastcycle/lib` into the deployment root
  (`live_items.tsv`, sixth column).
- `scripts/lib/safe_rm.sh` for the station cleanup.

## Usage examples

```bash
# the artifact the live target installed (what the custody harness invokes)
bash scripts/custody/guards/con216_host_report_ps_failure_live.sh \
     --artifact /tmp/constitution-custody-live/CON-216/scripts/fastcycle/host/host_report.py

# the working-tree module, for a manual look
bash scripts/custody/guards/con216_host_report_ps_failure_live.sh
```

## Edge cases

- **The artifact is absent or unreadable** — exit 2 before any observation.
- **`python3` or `ps` is missing** — exit 2: without a working `ps` the positive
  needle E0 cannot be observed and a zero would prove nothing.
- **The deployed module cannot be imported** (its `../lib` did not travel with
  it) — exit 2 with the import error, never a PASS.
- **The host's real `ps` reports zero threads** — `E0` FAILs and the verdict is
  a failure, because on such a host a zero is not evidence of a failed `ps`.
- **`FC_GUARD_THREADS` set by the caller** — the guard clears it in the child, so
  the `ps` path is always the one exercised.

## Internal behaviour

1. Builds one `mktemp` station holding two `ps` shims: one that exits 3, one that
   succeeds and prints three lines.
2. `E0` — positive needle: with the host's REAL `ps` the module must read a
   POSITIVE thread count.
3. `L1` — the defect: with `ps` failing, the count must be `None`, never `0`.
4. `L2` — the harm: with `ps` failing, `probe_thread_headroom()` must report
   `reason=unmeasured`; `thread_headroom` equal to the declared soft limit is the
   false measurement.
5. `L3` — channel control: a succeeding shim printing three lines must be read as
   three threads, so L1/L2 are about `ps` FAILING and not about `ps` being
   replaced.
6. One `PASS`/`FAIL` line per assertion, then `VERDICT:`; every verdict-bearing
   line carries its case id (§11.4.50 comparability).
7. The station is removed on exit through `safe_rm_rf`; the deployed artifact is
   only read.

## Related scripts

- `scripts/fastcycle/host/host_report.py` — the artifact.
- `scripts/fastcycle/tests/test_host_report_probe_thread_headroom_r2_regression.sh`
  — the item's own suite (case `PS_FAILS`).
- `scripts/custody/probes/live_artifact_probe.sh` — the probe whose live target
  supplies `--artifact` here.
- `scripts/custody/probes/live_items.tsv` — the per-item DATA row for CON-216.
- `docs/scripts/record_custody_pairs.md` — the custody harness guide.

## Last verified

2026-12-08 — RED on the pre-fix module (`bf15deeb^`): `L1` FAIL (`threads=0`) and
`L2` FAIL (`reason=unreadable_threads`, `thread_headroom=50000`); GREEN on the
current artifact: 4/4 PASS. Recorded at `runtime` class in
`docs/qa/custody/CON-216/{red.txt,green.txt}`.
