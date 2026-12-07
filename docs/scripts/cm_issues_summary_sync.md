# cm_issues_summary_sync.sh

| Field | Value |
| --- | --- |
| Gate | `CM-ISSUES-SUMMARY-SYNC` |
| Anchor | §11.4.12 |
| Script | `scripts/gates/cm_issues_summary_sync.sh` |
| Paired mutation test | `scripts/gates/cm_issues_summary_sync_mutation_test.sh` |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T21:43:39Z |
| Status | implemented |
| Last verified | 2026-12-07 |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)


## Overview

§11.4.12 makes `Issues_Summary.md` an always-sync companion of `Issues.md` with
its HTML and PDF exports travelling alongside it. This gate asserts the four
obligations that make the companion real: the summary exists and is non-empty,
it carries its own §11.4.44 revision header (so its freshness is readable), a
declared regeneration wrapper exists and names it (a summary with no regeneration
path is stale by construction), and its enabled exports are at least as new as
the summary itself.

## Prerequisites

- `bash` 4+, `git`, `grep`, `stat`.
- `docs/Issues.md` (the trigger), `docs/Issues_Summary.md`, and — when export is
  enabled — `docs/Issues_Summary.html` + `.pdf`.
- A sync wrapper; the default is `scripts/testing/sync_issues_docs.sh`.

## Usage examples

```bash
# default: the enclosing git work-tree
scripts/gates/cm_issues_summary_sync.sh

# an explicit consumer root / wrapper / declared export state
scripts/gates/cm_issues_summary_sync.sh --root /path/to/project \
  --wrapper scripts/testing/sync_issues_docs.sh --exports enabled

# consumer DATA via the environment
CM_ISSUES_SUMMARY_SYNC_EXPORTS=disabled scripts/gates/cm_issues_summary_sync.sh

# regenerate the pair when it is stale (the declared wrapper)
scripts/testing/sync_issues_docs.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no `Issues.md`, or export
declared disabled).

## Edge cases

- **No `docs/Issues.md`** → SKIP: a project that tracks no open items here owes no
  summary. That SKIP is distinct from a missing summary while the tracker exists,
  which is a FAIL (`reason=ABSENT`).
- **A zero-length summary** is a FAIL (`reason=EMPTY`): an empty summary
  summarises nothing.
- **A summary with no §11.4.44 header** is a FAIL (`reason=NO_REVISION_HEADER`):
  its freshness cannot be read, so it cannot be proven current.
- **A wrapper that does not name the summary** is a FAIL
  (`reason=WRAPPER_IGNORES_SUMMARY`) — the §11.4.53 discipline that the canonical
  wrapper has no `--issues-only` flag, expressed mechanically.
- **Export disabled** skips only the `.html`/`.pdf` parity legs and still asserts
  presence, non-emptiness, the header and the wrapper.

## Internal behaviour

1. Control needles before any verdict (§11.4.201(6), §11.4.273): the revision
   reader must accept both §11.4.44 shapes AND reject a header-less fixture; the
   mtime reader must distinguish an older from a newer file. A reader that
   accepted everything, or nothing, exits 2 rather than producing a verdict.
2. Checks summary presence → non-emptiness → header → wrapper presence → wrapper
   mentions the summary → enabled export parity.
3. Emits `OK`/`FAIL` lines with a machine-readable `reason=`, a `SUMMARY` line and
   a `VERDICT:` line; the exit code mirrors the verdict.

## Related scripts

- `scripts/testing/sync_issues_docs.sh` — regenerates the summary and its exports.
- `scripts/gates/cm_fixed_summary_sync.sh` — the symmetric §11.4.53 gate.
- `scripts/gates/cm_readme_doc_link_freshness.sh` — checks the README rows that
  point at this pair.
