# mechanical/lib/mech_common.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-05T09:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Exported surface](#exported-surface)
  - [Exit-code vocabulary (§11.4.201) — readonly integers](#exit-code-vocabulary-114201-readonly-integers)
  - [Functions](#functions)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview
A small, dependency-light shell library **sourced** by every tool under `scripts/mechanical/`. It is not a
command-line tool: it has no entry point, prints nothing on its own, and does nothing when executed — sourcing it
only defines functions and a handful of readonly constants.

It carries three things that would otherwise be re-implemented (and mis-implemented) in each tool:

1. the shared **exit-code vocabulary** (§11.4.201),
2. **ANSI stripping** and **order-independent test-summary parsing**,
3. **tree fingerprinting and manifest diffing** used to prove a source tree was not modified.

It renders **no verdict about correctness** (§11.4.274(d)). It parses, fingerprints and compares; whether a measured
result means a fix is correct is the reading agent's judgment.

## Prerequisites
- `bash` ≥ 4, `sed`, `grep`, `find`, `sort`, `md5sum`, `awk`, `xargs`.
- Source it with an absolute-ish path resolved from the calling script:
  ```bash
  source "$(dirname "${BASH_SOURCE[0]}")/lib/mech_common.sh"
  ```

## Exported surface

### Exit-code vocabulary (§11.4.201) — readonly integers
| Constant | Value | Meaning |
| --- | --- | --- |
| `MECH_EXIT_OK` | `0` | the operation ran and the outcome matched expectation |
| `MECH_EXIT_FINDING` | `1` | the operation ran and found something (residue, drift, violated expectation) |
| `MECH_EXIT_CANNOT_RUN` | `2` | the operation **could not run** (bad args, missing target/dependency, unparseable output) |
| `MECH_EXIT_TIMEOUT` | `3` | a bounded wait expired without the condition holding |

`0`, `1` and `2` are deliberately three different facts: "found nothing", "found something" and "could not look" are
not interchangeable, and a tool that collapses them turns a broken instrument into a clean bill of health.

### Functions
| Function | Contract |
| --- | --- |
| `mech_die MESSAGE…` | print `ERROR: <message>` to **stderr** and `exit 2`. Never returns. |
| `mech_need CMD…` | every named command must be on `PATH`, else `mech_die`. Use it before any work. |
| `mech_strip_ansi` | stdin → stdout with CSI and OSC escape sequences removed. |
| `mech_parse_summary FILE` | print `<passed> <failed>` from the **last** line of `FILE` naming both counts; returns `2` when no such line exists. |
| `mech_summary_line FILE` | print the raw ANSI-stripped line `mech_parse_summary` matched, so a reader can audit the parse. |
| `mech_fingerprint_tree DIR` | print one deterministic hash of `DIR`'s file contents (sorted manifest, md5summed). |
| `mech_manifest_tree DIR OUTFILE` | write `<md5>  <relpath>` per file, sorted — the actionable form of a fingerprint. |
| `mech_manifest_diff BEFORE AFTER` | print each path whose content changed, appeared or vanished; **empty output means byte-identical**. |
| `mech_log LEVEL MESSAGE…` | uniform `[LEVEL] message` diagnostics on **stderr**. |

## Usage examples
```bash
#!/usr/bin/env bash
set -uo pipefail
source "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/lib/mech_common.sh"

mech_need grep md5sum                       # CANNOT_RUN if either is absent

if counts="$(mech_parse_summary "$log")"; then
  passed="${counts% *}"; failed="${counts#* }"
else
  mech_die "suite produced no parseable summary — an unparseable run is not a pass"
fi

before="$(mech_fingerprint_tree "$tree")"
# … work that must not touch $tree …
after="$(mech_fingerprint_tree "$tree")"
[ "$before" = "$after" ] || mech_die "the source tree changed"
```

## Edge cases
- **`mech_parse_summary` is order-independent by construction.** Real harnesses print `58 passed, 0 failed` on
  success and `3 failed, 55 passed` on failure — the fields **swap**. Positional parsing ("the first number is
  passes") reads a failing run as 3 passes and calls it green. Each count is located by its own label, and the
  label patterns are overridable through `MECH_SUMMARY_PASS_PATTERN` / `MECH_SUMMARY_FAIL_PATTERN` (defaults
  `[0-9]+[[:space:]]*passed` and `[0-9]+[[:space:]]*failed`).
- **`mech_strip_ansi` carries two measured defects in its history, both of which are why it looks unusual.**
  (a) GNU sed 4.9 did **not** interpret `\x1b` in these expressions, so an ANSI strip written that way was a silent
  no-op and every downstream `grep` ran against still-coloured text; the ESC and BEL bytes are therefore built with
  `printf` and interpolated. (b) Under a UTF-8 locale the `[@-~]` bracket **range** does not match what it appears to
  match, so the strip under-removed; `LC_ALL=C` on the `sed` invocation is load-bearing.
- **Setting the wrong summary pattern is silent.** A pattern that matches nothing makes `mech_parse_summary` return
  `2`, which the callers treat as `CANNOT_RUN` — the loud path. But a pattern that matches the *wrong* line reports
  counts from the wrong place; `mech_summary_line` exists so the reader can audit which line was matched.
- **`mech_fingerprint_tree` hashes file contents only.** Adding an empty directory, or changing a mode bit, does not
  change the fingerprint. Use `mech_manifest_tree` + `mech_manifest_diff` when you need to name the files that moved.
- **`mech_die` always exits `2`.** There is no variant that exits `1`; a substantive finding is the caller's to
  `exit "$MECH_EXIT_FINDING"` explicitly.
- Double-sourcing is guarded.

## Internal behaviour
- All progress and error text goes to **stderr** (`mech_log`, `mech_die`); results go to **stdout**, so a caller can
  capture a result without diagnostic noise.
- Fingerprinting and manifesting both `cd` into the target directory in a subshell, so the caller's working directory
  is untouched.
- `mech_manifest_diff` sorts both manifests first (`LC_ALL=C`), so input order never matters, and prints the
  `$NF` field of `comm -3` output — the path — deduplicated.
- Nothing here forks a per-file subprocess: the whole tree is one `find | sort | xargs md5sum` pipeline, which matters
  because these tools run inside gates.

## Related scripts
- `scripts/mechanical/tests/lib/assert.sh` — the test-side assertion helpers; deliberately independent of this
  library's test harness.
- `scripts/mechanical/mutation_harness.sh`, `residue_scan.sh`, `census_query.sh`, `anchor_census.sh`,
  `suite_fanout.sh`, `await_condition.sh` — the six consumers.
- `scripts/mechanical/tests/test_mech_common.sh` — 17 assertions, including the two control needles that exist
  because the `sed` defects above were **real** and were caught on 2026-09-08 while building the library.
- `Constitution.md` §11.4.201, §11.4.273, §11.4.274.

## Last verified
2026-12-05T09:00:00Z — `bash scripts/mechanical/tests/test_mech_common.sh` → `17 passed, 0 failed`
(via `scripts/mechanical/tests/run_all.sh`: `test_mech_common.sh rc=0 17 passed 0 failed`).
