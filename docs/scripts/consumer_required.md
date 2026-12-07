# consumer_required.sh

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

`consumer_required.sh` is a **sourced** POSIX-`sh` helper for SpecKit-004 fastcycle tests that exercise
consumer-project data (tracker DB, `specs/`, `config/`, `device/` trees) which does not exist in the canon
repository. `fc_require_consumer <path>...` exits `77` — an honest SKIP, `topology_unsupported` per
§11.4.3/§11.4.69 — naming each absent path, and **never a PASS**.

Its sibling `consumer_section.sh` exists because this helper's all-or-nothing granularity is wrong for tests
that mix canon-runnable and consumer-only sections; the two are kept apart on purpose so this file's mutation
sweep stays bound to `test_consumer_required_helper.sh`.

## Prerequisites

- A POSIX shell that runs under both `bash` and `dash` (the full-suite runner runs a `#!/bin/sh` test with
  `sh`). The helper deliberately reads **no** bash-only variable: `BASH_SOURCE` is empty under dash, which
  resolved the root to `/` and produced a false SKIP (review F1).
- `sqlite3` only for the optional `fc_require_items` function, and only when the DB and schema are readable.

## Usage examples

```bash
. "$(dirname "$0")/lib/consumer_required.sh"
fc_require_consumer docs/requests/tracker.db specs config
```

```bash
# an env override redirects the input: pass the EFFECTIVE path the run will read
fc_require_consumer "${FC_TIMER_RED_PREBUILD:-docs/requests/prebuild.sh}"
```

## Exit codes

| Code | Meaning |
| --- | --- |
| `0` | Every named path exists (or `sqlite3`/the schema/item is unavailable and absence could not be proven). |
| `2` | `fc_require_items` was given a non-numeric item id. |
| `77` | Honest SKIP: a named path is absent, or the consumer root is unresolvable. The LAST line of stdout ends in `reason=topology_unsupported`. |

`77` is the house SKIP convention, outside the C-001 0–4 table — a caller that treats any non-zero as failure
would report a topology skip as a product defect. The helper itself never returns `1`, because `1` is
reserved for findings.

## Internal behaviour

- **Root resolution uses `$0`, not `BASH_SOURCE`.** In a sourced file `$0` is the calling script under every
  POSIX shell, and the root is four directories above the test, which lives at
  `<consumer>/<canon>/scripts/fastcycle/tests/<test>.sh`.
- **Absolute paths are checked as given**, never re-rooted. This closes review F2's defect: a test whose input
  can be redirected by an env override must pass the **effective** path it will actually read, so the SKIP
  fires only when the input the run genuinely needs is absent (§11.4.201(1) — a false-positive refusal is as
  bad as a false pass).
- **`reason=<code>` must be the LAST line**, because the runner reads the reason from the last line (review
  F9). Any change that appends output after the SKIP line breaks the runner's parse.
- **`fc_require_items` is conservative by design**: a missing `sqlite3`, an unreadable `pragma_table_info`, a
  malformed SELECT, or the absence of the `items` table all `return 0` — it SKIPs only on **proven** absence
  of the requested ids, never on "the query failed".
- **Git-environment hermeticity**: fourteen `GIT_*` variables are cleared before any resolution, matching
  `constitution_layout.sh`'s `CL_GIT_SCRUB_VARS` list (checked by `git_env_class_census.py`).

## Edge cases

- **`$0` empty** (e.g. `sh -c '. lib/consumer_required.sh; fc_require_consumer x'`) makes the root
  unresolvable, which is an honest `77` naming the unresolvable root — not a silent pass.
- **An item id containing non-digits** exits `2` rather than running a malformed query.
- **A test that only *sometimes* needs consumer data** should use `consumer_section.sh`; using this helper
  turns the whole run into a SKIP.
- **Not covered:** the helper does not distinguish "absent because not checked out" from "absent because the
  consumer legitimately has no such feature" — both are `topology_unsupported`.

## Related scripts

- `consumer_section.sh` — the one-section granularity sibling with `fc_consumer_section` /
  `fc_consumer_exit`, and the honest `77` for a partial run.
- `test_consumer_required_helper.sh` — this helper's own test, under both bash and dash, with data present and
  absent and with absolute effective paths.
- `scripts/lib/constitution_layout.sh` — the authoritative `CL_GIT_SCRUB_VARS` list this helper mirrors.
