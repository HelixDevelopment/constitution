# zap_run_scan.md — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T21:39:40Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Outputs](#outputs)
- [Exit codes](#exit-codes)
- [Edge cases — what a reader gets wrong](#edge-cases-what-a-reader-gets-wrong)
- [Side effects](#side-effects)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Source: `scripts/zap/zap_run_scan.sh` (a CLI in `scripts/zap/`).

## Overview

Runs ZAP's own `zap-baseline.py` inside the official container image against `ZAP_TARGET` — a one-shot
rootless-podman run with `--network host` — and captures the real alerts as evidence
(`zap-report.json`, `zap-report.html`, `zap.log`, plus a Markdown report). The verdict is ZAP's own
convention, not a count invented here: `0` no alerts, `1` WARN present, `2` FAIL present, `anything >2`
a scan error reported as exit 2.

## Prerequisites

- `podman` on `PATH` (rootless). Missing → exit 2 before any evidence directory exists.
- The ZAP image (`ZAP_IMAGE`, default `docker.io/zaproxy/zap-stable`) locally or pullable.
- `ZAP_TARGET` set to a base URL reachable **from the container**; `--network host` is always used, so on
  Linux `http://127.0.0.1:8080` works.
- `jq` for an exact alert count; a `grep -c '"alertRef"'` fallback is used otherwise.

## Usage examples

```sh
ZAP_TARGET=http://127.0.0.1:8080 bash zap_run_scan.sh
ZAP_TARGET=https://staging.example.test bash zap_run_scan.sh /path/to/project
ZAP_TARGET=http://127.0.0.1:8080 bash zap_run_scan.sh . -- -a -j
```

| Argument | Meaning |
| --- | --- |
| first non-`--` word | project root (must be a directory, else exit 2); later bare words are ignored |
| `--` | the rest is appended to the `zap-baseline.py` args after `-t`, `-J`, `-r` |

Measured without `ZAP_TARGET` on a host with podman:

```text
[zap][ERROR] ZAP_TARGET unset. Set it to the base URL to scan, e.g.:
[zap][ERROR]   ZAP_TARGET=http://127.0.0.1:8080 bash zap_run_scan.sh
```

exit 2, and no `qa-results/zap/` directory is created.

## Outputs

| Path | Content |
| --- | --- |
| `<evid>/zap-report.json` | ZAP's own JSON alert report — the evidence for the count |
| `<evid>/zap-report.html` | ZAP's human report |
| `<evid>/zap.log` | combined output of the container run |
| `<evid>/ZAP_SCAN_REPORT.md` | project root, target, image, real alert count |

## Exit codes

| Code | Meaning |
| --- | --- |
| 0 | `zap-baseline.py` exited 0 (no WARN/FAIL alerts) |
| 1 | `zap-baseline.py` exited 1 or 2 (WARN and/or FAIL alerts present) |
| 2 | podman missing, `ZAP_TARGET` unset, project root missing, or `zap-baseline.py` exited > 2 |

## Edge cases — what a reader gets wrong

- **`zap-baseline.py` is PASSIVE**: it spider and passively scans, it does not run active attacks. A clean
  run does not mean the target is free of injectable flaws.
- **Exit 1 is a finding, not a failure to run.** Collapsing 0/1/2 into pass/fail loses the difference
  between "alerts found" and "the scan could not run".
- **The count comes from `.site[]?.alerts[]`; an alerts-later summary section in ZAP's JSON can inflate a
  grep-based fallback count.** Prefer `jq`.
- **`-J`/`-r`/`-t` are already passed**; a caller that also passes them through `--` makes ZAP use the last
  occurrence and the script then reads a report the caller redirected elsewhere (count 0).
- **The mount is `-v <evid>:/zap/wrk:Z`**, so the container writes as the mapped user; on a filesystem
  without SELinux relabelling support the `:Z` suffix is harmless, but a read-only mount would break the
  report path.
- **The image is pulled implicitly by `podman run`** — a several-hundred-MB download the first time, which
  this script does not announce or bound.

## Side effects

Creates `<root>/qa-results/zap/<stamp>/`; pulls the image if absent; performs network requests at
`ZAP_TARGET` (passive, but they appear in the target's logs). Read-only on the project tree.

## Internal behaviour

Parse `[root] [-- extra...]` → validate root → require podman → require `ZAP_TARGET` → resolve image and
evidence dir → `podman run --rm --network host -v <evid>:/zap/wrk:Z <image> zap-baseline.py -t <target>
-J zap-report.json -r zap-report.html [extra...]` → map `>2` to exit 2 → count alerts → write the report →
exit 0 when ZAP exited 0, else 1.

## Related scripts

| File | Relation |
| --- | --- |
| [zap_lib](zap_lib.md) | `zap_have_podman`, `zap_image`, `zap_evidence_dir` |
| [zap_install_check](zap_install_check.md) | Proves podman and the image before the first scan |
| [hawkscan_run_scan](hawkscan_run_scan.md) | The other DAST connector — but SaaS-backed and fail-OPEN on a missing key |
| [trivy_run_scan](trivy_run_scan.md) | SCA scanning, the complement to this DAST scan |

## Last verified

2026-12-04 (source read in full; executed the unset-`ZAP_TARGET` path — the output above is real). No scan
was run: no local target was started and no image was pulled on this host.
