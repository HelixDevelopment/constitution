# cm_continuation_doc_insync.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-07T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes](#exit-codes)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Honest boundary](#honest-boundary)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

## Overview
The `CM-CONTINUATION-DOC-INSYNC` gate for **§12.10** and the **§11.4.44** revision header. §12.10 requires a
resumption document a fresh session can read to continue where the previous one stopped; §11.4.44 requires
every in-scope tracked Markdown document to carry a readable revision header. This gate checks the *decidable*
half of that mandate — the five clauses a file check can settle without judging prose:

| Reason code | Condition |
| --- | --- |
| `UNTRACKED` | the document exists on disk but is not tracked (a clone resumes from nothing) |
| `NO_REVISION_HEADER` | no `\| Revision \| <n> \|` row |
| `REVISION_NOT_POSITIVE` | `Revision` present but `< 1` |
| `NO_LAST_MODIFIED` / `BAD_TIMESTAMP` | no `\| Last modified \| … \|` row, or an unparseable value |
| `FUTURE_TIMESTAMP` | a `Last modified` more than 300 s in the future (fabricated, not clock skew) |
| `TOO_THIN` | fewer than `--min-lines` (default 20) non-blank lines: a placeholder, not a resumption document |
| `CONFLICT_MARKERS` | an unresolved `<<<<<<<` / `>>>>>>>` / `=======` marker is committed |

## Prerequisites
- `bash`, `git`, GNU `date` (for timestamp parsing), `awk`, `grep`.

## Usage examples
```bash
scripts/gates/cm_continuation_doc_insync.sh                       # docs/CONTINUATION.md in this repo
scripts/gates/cm_continuation_doc_insync.sh --root /path/to/project
scripts/gates/cm_continuation_doc_insync.sh --doc docs/HANDOFF.md --min-lines 40 --verbose
```

## Exit codes
| Code | Meaning |
| --- | --- |
| 0 | PASS — present, tracked, header-valid, substantial, marker-free |
| 1 | FAIL — one or more clauses violated (each cited by reason code) |
| 2 | BLIND — unusable root, not a git work-tree, or the header extractor failed its control needle |
| 3 | SKIP — this project declares no continuation document at the declared path |

## Edge cases
- **A project that declares no document SKIPs, it does not PASS.** Absence reported as success is exactly the
  bluff shape this gate family exists to prevent; the SKIP is explicit and machine-readable.
- **The revision header must be a table row.** The gate reads `^\| Revision \|`, so prose such as
  "Revision 15" in a sentence does not satisfy §11.4.44 — the header is a data structure, and a reader that
  cannot extract it cannot report document state (§11.4.44: read the literal, never infer freshness).
- **300 s of future slack** absorbs clock skew between the writer and this reader; a wider gap is treated as a
  fabricated stamp.
- **`=======` is matched only as a whole line**, so a Markdown table separator or a setext heading cannot
  produce a false `CONFLICT_MARKERS`.
- **Table-header rows (`| Field | Value |`) count toward the non-blank floor**; the floor is a substance
  check, not a prose metric.

## Internal behaviour
1. A control needle proves the revision-header extractor sees a header it is known to contain; failure is BLIND.
2. Absence of the document → SKIP (exit 3).
3. Tracked-ness via `git ls-files --error-unmatch`; a non-repository root is BLIND, not a silent pass.
4. `Revision` is parsed by stripping non-digits from the third pipe-field; `Last modified` is trimmed and
   parsed with `date -u -d`.
5. Non-blank line count and conflict-marker scan.
6. Summary + `VERDICT:` line.

## Honest boundary
The gate proves the document is **present, tracked, header-valid, substantial and marker-free**. It does not
prove the prose inside is **current**: freshness is enforced at the write seam (§11.4.106(F) — a commit whose
staged set moves live state while CONTINUATION is stale is refused by the hook and the pre-build gate), and no
file-content check can decide it by reading the document alone. A PASS here is never a freshness claim.

## Related scripts
- `cm_continuation_doc_insync_mutation_test.sh` — paired §1.1 mutation test (9 sub-cases).
- `scripts/gates/cm_docs_composite_sync.sh` — the export-freshness sibling (HTML/PDF mtimes).
- `scripts/doc_revision_bump.sh` — the authoritative writer of the `Revision` / `Last modified` header.

## Last verified date
2026-12-07 — gate PASS on this repository (`docs/CONTINUATION.md`, revision 15, 357 non-blank lines);
mutation test 9/9 sub-cases as required.
