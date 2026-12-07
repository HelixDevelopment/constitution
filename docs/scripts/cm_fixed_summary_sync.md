# cm_fixed_summary_sync.sh

| Field | Value |
| --- | --- |
| Gate | `CM-FIXED-SUMMARY-SYNC` |
| Anchor | §11.4.53 |
| Script | `scripts/gates/cm_fixed_summary_sync.sh` |
| Paired mutation test | `scripts/gates/cm_fixed_summary_sync_mutation_test.sh` |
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

§11.4.53 makes `docs/Fixed_Summary.md` the symmetric short-form summary of
`docs/Fixed.md`, regenerated whenever `Fixed.md` changes, with HTML + PDF exports
travelling with the Markdown — "stale exports are §11.4.53 violations regardless
of whether the underlying `.md` is correct". The closed archive is exactly where
an unrefreshed summary does the most damage: a reader trusts the short form to
know what is finished. This gate asserts presence, header, regeneration path and
export parity for that pair.

## Prerequisites

- `bash` 4+, `git`, `grep`, `stat`.
- `docs/Fixed.md` (the trigger), `docs/Fixed_Summary.md`, and — when export is
  enabled — `docs/Fixed_Summary.html` + `.pdf`.
- A sync wrapper; the default is `scripts/testing/sync_issues_docs.sh`, the
  canonical wrapper the anchor names (it has no `--issues-only` mode).

## Usage examples

```bash
# default: the enclosing git work-tree
scripts/gates/cm_fixed_summary_sync.sh

# an explicit consumer root / wrapper / declared export state
scripts/gates/cm_fixed_summary_sync.sh --root /path/to/project \
  --wrapper scripts/testing/sync_issues_docs.sh --exports disabled
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no `Fixed.md`, or export
declared disabled).

## Edge cases

- **No `docs/Fixed.md`** → SKIP: a project that has closed nothing owes no
  summary. A missing summary while `Fixed.md` exists is a FAIL
  (`reason=ABSENT`).
- **A zero-length summary** is a FAIL (`reason=EMPTY`).
- **A summary with no §11.4.44 header** is a FAIL (`reason=NO_REVISION_HEADER`).
- **A wrapper that never names `Fixed_Summary`** is a FAIL
  (`reason=WRAPPER_IGNORES_SUMMARY`): a summary with no regeneration path is
  stale by construction.
- **An enabled export that was never produced** is a FAIL (`reason=ABSENT`), and a
  backdated one is a FAIL (`reason=STALE`); export disabled is a declared SKIP of
  those legs only.

## Internal behaviour

1. Control needles before any verdict (§11.4.201(6), §11.4.273): the revision
   reader must accept both §11.4.44 shapes and reject a header-less fixture; the
   mtime reader must distinguish an older from a newer file.
2. Checks summary presence → non-emptiness → header → wrapper presence → wrapper
   names the summary → enabled export parity.
3. Emits `OK`/`FAIL` lines with a machine-readable `reason=`, a `SUMMARY` line and
   a `VERDICT:` line; the exit code mirrors the verdict.

## Related scripts

- `scripts/testing/sync_issues_docs.sh` — regenerates both summaries (§11.4.12 + §11.4.53).
- `scripts/gates/cm_issues_summary_sync.sh` — the symmetric §11.4.12 gate.
- `scripts/gates/cm_readme_doc_link_freshness.sh` — checks the README rows that
  point at this pair.
