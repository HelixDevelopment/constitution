# consumer_section.sh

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

`consumer_section.sh` is a **sourced** POSIX-`sh` helper for fastcycle tests that mix canon-runnable sections
with sections reading consumer-project data (tracker DB, `specs/`, `config/`, `qa-results/` trees absent from
the canon repository). Unlike `consumer_required.sh`, which SKIPs the **whole test**, this one skips **one
consumer-data section** (CON-092 / CON-093) and then turns a passing run with a skipped section into the
honest SKIP exit `77`.

The two helpers are kept in separate files on purpose: `consumer_required.sh`'s mutation sweep is bound to
`test_consumer_required_helper.sh`, which never calls these functions. These functions have their own RED test
(`test_consumer_section_con092_red.sh`) and their own mutants
(`test_consumer_section_con092_mutations.sh`), so a shared sweep would be testing the wrong surface.

## Prerequisites

- POSIX `sh` under both `bash` and `dash`.
- The consumer root is resolved four levels above the calling test, via `$0` — the same convention as
  `consumer_required.sh`, for the same dash-`BASH_SOURCE` reason.

## Usage examples

```bash
. "$(dirname "$0")/lib/consumer_section.sh"

if fc_consumer_section "tracker-status" docs/requests/tracker.db; then
  # ... consumer-data section: runs only when every path exists
fi
# ... canon-runnable sections run unconditionally ...

fc_consumer_exit "$rc"   # the test's own verdict rc
```

## Exit codes

`fc_consumer_section` returns `0` (run the section) or `1` (skip it); it does not exit the process.

| `fc_consumer_exit` code | Meaning |
| --- | --- |
| `0` | The test's own `rc` was `0` **and** nothing was skipped — a full PASS. |
| any non-zero `rc` passed in | That `rc` is re-exited unchanged: **a FAIL is never turned into a SKIP**. |
| `2` | `fc_consumer_exit` was given a non-numeric argument. |
| `77` | The test's own `rc` was `0` but at least one section was skipped — the run is **not** a full PASS. |

The crucial rule is the second row: a genuine failure is propagated verbatim, so a consumer-data skip can
never launder a real defect into `77`. And `77` here is a *downgrade of a would-be pass*, never an upgrade of
a failure.

## Internal behaviour

- **Skips are counted, not boolean.** `FC_CONSUMER_SECTIONS_SKIPPED` accumulates across sections and is the
  only thing that decides `77`, so a test with three canon sections and one skipped consumer section still
  reports its canon results before downgrading.
- **One visible line per skip**, `SKIP-SECTION: <label>: consumer-project files absent under <root>: <paths>
  reason=topology_unsupported`, so the reader sees *which* section and *which* paths.
- **Path resolution is identical to `fc_require_consumer`**: absolute paths checked as given, relative paths
  under the consumer root. This file additionally handles the unresolvable-root case for a **relative** path
  by marking it missing, rather than accidentally checking `/relative` at the filesystem root.
- **Local variables are `unset` before `return`** so a caller sourcing the file in a loop does not inherit
  `_fcs_*` state.

## Edge cases

- **Unresolvable root + absolute paths** still checks the absolute path as given, so an env-overridden
  effective path works even when `$0` gave no root.
- **A skipped section is never silently green**: the run cannot end at `0` once any section skipped.
- **Ordering matters**: `fc_consumer_exit` must be the last thing the test does; calling it before the canon
  sections finish would downgrade or exit early.
- **Not covered:** the helper does not verify that a *present* consumer path is actually usable (a
  zero-byte DB passes), so its SKIP is a presence check only.

## Related scripts

- `consumer_required.sh` — the all-or-nothing sibling; use it when the whole test targets a consumer layout.
- `test_consumer_section_con092_red.sh` — this helper's own RED test.
- `test_consumer_section_con092_mutations.sh` — the paired mutants bound to those functions specifically.
