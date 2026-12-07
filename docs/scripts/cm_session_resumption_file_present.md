# cm_session_resumption_file_present.sh — user guide (§11.4.18)

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T20:31:36Z |
| Status | active |
| Status summary | Implements the §11.4.131 standing session-resumption file check; presence + §11.4.44 header + tracked + freshness budget |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
- [Configuration (consumer DATA — §11.4.35)](#configuration-consumer-data-11435)
- [Edge cases and honest boundaries](#edge-cases-and-honest-boundaries)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)


## Overview

§11.4.131 requires a STANDING session-resumption file so a fresh session resumes work
from one committed artefact instead of re-deriving state; §12.10 names
`docs/CONTINUATION.md` as that artefact. Until this gate existed the requirement was a
NAME with no executable seam, so a missing, untracked or silently stale resumption file
would have been invisible: nothing failed, nothing warned, and the next session simply
started from the wrong picture of the work.

The gate asserts four conditions, each separately: the file is PRESENT and above a
real-document size floor; it carries a §11.4.44 header (Revision + Last modified) in
its first 20 lines, so freshness is readable from the document's own head rather than
inferred from mtime; it is TRACKED by git when the root is a work tree (an untracked
file does not survive a fresh clone — §11.4.215); and its Last-modified stamp is inside
the consumer's declared age budget.

## Prerequisites

- bash 4+, coreutils and grep. `cm_no_byte_identical_fork` additionally needs
  `sha256sum`/`shasum` and `find`; `cm_mandatory_translation_review` needs `python3`
  for the syntax check only (absent → BLIND, never PASS).
- No credentials, no network, no engine binary: every one of these gates is read-only.
- Optional: git, for the tracked-file check in `cm_session_resumption_file_present`
  (skipped outside a work tree).

## Usage

```
scripts/gates/cm_session_resumption_file_present.sh [--root DIR]
```

Exit contract shared by all four gates: `0` PASS · `1` FAIL · `2` BLIND (an input the gate
cannot read) · `3` SKIP (declared disabled — never a fabricated PASS) · `64` usage error.
Every run prints a machine-readable `VERDICT:` line first, then one line per finding.

## Configuration (consumer DATA — §11.4.35)

| Variable | Default | Meaning |
| --- | --- | --- |
| `CM_RESUMPTION_FILE` | `docs/CONTINUATION.md` | repo-relative resumption file; `-` = honestly disabled (SKIP) |
| `CM_RESUMPTION_MAX_AGE_DAYS` | `30` | age budget in days; `0` disables the age check only |
| `CM_RESUMPTION_MIN_BYTES` | `200` | real-document floor; below it the file is a stub |

No project path is hardcoded: every location is consumer data with a sensible default, so
the gate travels to any incorporating project unchanged.

## Edge cases and honest boundaries

- **Both header forms are accepted.** The bold form (`**Revision:** N`) and the
  two-column metadata-table form (`| Revision | N |`) this project's CONTINUATION.md has
  used since revision 8. Accepting only one would refuse a compliant document.
- **No git repository** — the tracked check is skipped, not failed: a scratch tree with
  no VCS is a legitimate fixture shape. Inside a work tree the requirement is absolute.
- **`CM_RESUMPTION_FILE=-`** is an honest SKIP (exit 3), never a PASS. A project that
  declares no resumption file has not satisfied §11.4.131; it has recorded the absence.
- **A missing file, an unparseable stamp, or an out-of-range integer** in the two numeric
  settings: the first FAILs, the second FAILs, the third is BLIND (exit 2), because a
  malformed budget means the gate cannot decide rather than that the tree is clean.

## Internal behaviour

Read-only. Arguments are parsed with `--root` for scratch-tree testing; then the file
is stat-ed, its first 20 lines grepped for both header lands, `git ls-files
--error-unmatch` consulted when applicable, and the header stamp parsed with `date -u -d`
and compared to now. Findings are accumulated so one run reports every violated
condition rather than only the first. Exit contract: 0 PASS · 1 FAIL · 2 BLIND ·
3 SKIP · 64 usage.

## Related scripts

- `scripts/gates/cm_session_resumption_file_present_mutation_test.sh` — the paired §1.1
  test: golden-good, control needle, and four condition mutations (presence, header,
  freshness, size) plus the tracked mutation in a throwaway git repo.
- `scripts/gates/cm_doc_revision_header_present.sh` — the sibling §11.4.44 gate that
  covers the whole document corpus; this gate re-checks only the resumption file's head.
- `docs/CONTINUATION.md` — the artefact this gate guards (§12.10).

## Last verified date

2026-12-06 — verified by running the gate on this tree (PASS) and running its paired
mutation test (all cases behaved).
