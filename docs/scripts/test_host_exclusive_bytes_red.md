# test_host_exclusive_bytes_red.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-05 |
| Last modified | 2026-12-05T07:40:00Z |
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

T141 RED test (SpecKit-004 "fast-dev-cycles", User Story 6, plan task T-F01, contract
`host-resource-attribution.md` HR-001) for the **btrfs exclusive-bytes measurement primitive** inside
`scripts/fastcycle/host/host_report.py attribute`.

It proves the tool's self-validating control needle (C-004 / §11.4.273 / §11.4.201(7)(b)) genuinely
distinguishes data that is **shared** from data that is **unshared**: a freshly reflinked copy of a known
file must report near-zero exclusive bytes, while a fresh unshared file must report its full size. Those
two fixtures are the contract's own "Protecting tests" line; everything else in this suite exists to make
that pair unforgeable.

## Prerequisites

- `bash`, `python3`.
- **btrfs.** The repository tree must live on btrfs (`findmnt -T . -o FSTYPE` = `btrfs`); the probe
  directory is created *under the repo* precisely because the measurement is only meaningful on the
  project's own volume.
- `cp --reflink=always` support on that filesystem.

## Usage examples

```bash
bash scripts/fastcycle/tests/test_host_exclusive_bytes_red.sh
```

```bash
# confirm the probe file really is an unshared extent before trusting a failure
findmnt -T . -o FSTYPE
```

No flags and no environment override.

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every check passed — **or** the suite SKIPped for a genuine environment gap (`SUMMARY pass=N fail=0 (SKIPPED, environment gap)`). |
| `1` | `host_report.py` absent, the probe directory is not creatable, `attribute` wrote no `--out` file despite exiting `0`, or any value assertion failed. |

The `0`-on-SKIP path is deliberate and is the one thing a caller must know: **exit `0` here does not
always mean the needle was proven.** Read the `SUMMARY` line, not just the status. This is the
`topology_unsupported`/`hardware_not_present` SKIP pattern (§11.4.69), and it is a legitimate `0` — but it
means "no evidence", not "evidence of correctness". There is no `2`/`3`/`4`; this is a harness, not a
C-001 verdict tool.

Within the inline Python assertion block there is a **cosmetic** defect worth naming so a reader does not
trust the number: it prints `SUMMARY pass=%d fail=%d % (0 if fail else 1, fail)`. When everything passes it
always prints `pass=1` regardless of how many checks ran, and when anything fails it prints `pass=0`. The
process exit status is correct; the count is not.

## Internal behaviour

- Creates a probe directory under the repository, `dd`-writes a known-size unshared file, records its
  size, then makes a second file with `cp --reflink=always` from the first.
- Invokes `attribute` and reads the emitted `needle` object only. The full attribute report schema
  (consumer rows, evidence objects, empty-consumer → value `0`) is T142's job and is deliberately **not**
  covered here.
- Asserts exact equality on the unshared file — not "nonzero" — and near-zero on the reflinked copy with
  `TOL = 4096`, then asserts the reflinked copy's exclusive bytes are **strictly less** than the unshared
  file's. That last comparison is what makes the needle a discriminator rather than two independent
  thresholds.
- The arithmetic that derives the expected values is computed inside the test file (derived oracle,
  §11.4.245), never imported from the tool.

**Measurement-instrument trap recorded in the header (§11.4.201(7)).** `btrfs filesystem du -s` run
immediately after a `dd`, with no interposed `sync`, reports `Total=Exclusive=0` for a genuinely
**unshared** file — delayed-allocation extents are not yet committed to the extent tree, so the
out-of-sync reading is indistinguishable from the reflinked-copy case the needle exists to detect.
Reproduced live on `/mnt/track1`, 2026-09-30; the same file after an interposed `sync` reports its full
size. The implementation must `sync` before every measurement, and the exact-equality assertion on the
unshared file is written tight enough that skipping the sync fails this suite rather than only the reflink
half.

## Edge cases

- **Non-btrfs host.** The probe-directory creation fails, the suite exits `1` with `RED: cannot create
  probe dir under repo` — an honest environment failure, not a SKIP.
- **`cp --reflink=always` refused.** Reported as an environment gap; the SKIP path exits `0`.
- **A reflinked copy that is not actually shared.** The `exclusive_bytes >= unshared.exclusive_bytes`
  assertion is the guard: it fails if the two measurements are not ordered as shared-vs-unshared.
- **`TOL = 4096`.** One btrfs sector. A copy that shares less than a full extent may legitimately report
  a few bytes; the tolerance is documented rather than silently widened.

## Related scripts

- `docs/scripts/host_report.md` — the tool under test; `attribute` is one of its four subcommands.
- `docs/scripts/test_host_cleanup_refusal_red.md` — T143, the `cleanup` sibling (HR-003/HR-004).
- `docs/scripts/test_host_limits_red.md` — T144, `limits` / `limits-diff` (HR-005/HR-006).
- `docs/scripts/fc_common.md` — the C-004 needle semantics this suite applies.
