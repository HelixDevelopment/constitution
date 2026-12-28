# cm_readme_export_sync.sh

| Field | Value |
| --- | --- |
| Gate | `CM-README-EXPORT-SYNC` |
| Anchor | §11.4.59 |
| Script | `scripts/gates/cm_readme_export_sync.sh` |
| Paired mutation test | `scripts/gates/cm_readme_export_sync_mutation_test.sh` |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-28T22:30:00Z |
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

§11.4.59 makes `README.md` a §11.4.12-class always-sync document whose HTML and
PDF exports refresh on every update, and names mtime parity as the enforced
contract: "README.html + README.pdf ≥ README.md", with the paired mutation
"backdates HTML+PDF → gate FAILs". This gate enforces exactly that relationship,
so the project's front page is never presented through a superseded export.

## Prerequisites

- `bash` 4+, `git`, `stat` (GNU or BSD).
- A `README.md` and, when export is enabled, `README.html` + `README.pdf`.

## Usage examples

```bash
# default: the enclosing git work-tree, export assumed enabled
scripts/gates/cm_readme_export_sync.sh

# an explicit consumer root and an explicitly declared export state
scripts/gates/cm_readme_export_sync.sh --root /path/to/project --exports enabled
scripts/gates/cm_readme_export_sync.sh --root /path/to/project --exports disabled

# consumer DATA via the environment
CM_README_EXPORT_SYNC_EXPORTS=disabled scripts/gates/cm_readme_export_sync.sh

# regenerate the exports when they are stale (the declared generator)
scripts/testing/sync_readme_export.sh
```

Exit codes: `0` PASS · `1` FAIL · `2` BLIND · `3` SKIP (no README, or export
declared disabled).

## Edge cases

- **Export disabled is a declared SKIP, never a silent PASS**: the gate prints the
  `CM_README_EXPORT_SYNC_EXPORTS=disabled` reason, so a project that truthfully
  exports nothing is distinguishable from one whose exports went stale.
- **An enabled export that was never produced** is a FAIL (`reason=ABSENT`), not
  a SKIP.
- **An unparsable export declaration** (`--exports maybe`) is BLIND (exit 2),
  never a pass by omission.
- **No README at all** → SKIP; a project with no README owes no README export.
- Equality is a PASS: an export written in the same second as the Markdown is not
  stale.

## Internal behaviour

1. Two control needles before any verdict (§11.4.201(6), §11.4.273): the mtime
   reader must return a number for a file it is known to contain, and must
   distinguish an older from a newer file — a reader that returned nothing would
   make every parity comparison vacuously true.
2. Reads the README's mtime, then each export's mtime; FAILs on absence,
   unreadability, unreadable mtime, or an export older than the Markdown.
3. Emits one `OK`/`FAIL` line per export, a `SUMMARY` line and a machine-readable
   `VERDICT:` line; the exit code mirrors the verdict.

## Formats switch (WP-S5, 2026-12-28)

With no `--exports` declaration the gate asks the shared formats switch (`scripts/formats_export_lib.sh`: env `DOCS_EXPORT`, then `docs/context/doc_export.policy`, then `config/formats_export.conf`, default off). Switch off: SKIP (exit 3) citing `formats_export`, so no pull request is failed for stale twins; twins are rendered at the tag by `release_all.sh`. Switch on: the mtime-parity rule above applies unchanged. Switch unreadable: BLIND (exit 2). `--exports enabled|disabled` still overrides. Tracked twins are not removed.

## Related scripts

- `scripts/testing/sync_readme_export.sh` — regenerates `README.html` / `README.pdf`.
- `scripts/gates/cm_readme_doc_link_freshness.sh` — the sibling §11.4.57 row-freshness gate.
- `scripts/gates/cm_docs_composite_sync.sh` — the corpus-wide §11.4.60 composite sweep.
