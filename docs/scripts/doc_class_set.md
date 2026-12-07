# doc_class_set.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-04 |
| Last modified | 2026-12-04T18:15:21Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Exit codes / return values](#exit-codes-return-values)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

## Overview

**This is a library. It is `source`d, never executed.** Mode `rw-rw-r--`. Its own header carries
`Last verified: 2026-12-04`.

`scripts/lib/doc_class_set.sh` is the **one enumeration of the §11.4.60 documentation classes** — "the project's
living state surface".

Before it existed, the class set was re-listed inline by every consumer (the exporter, the sync wrapper, the
release notes), so any new class — or any change to a Status-fleet discovery rule — had to be applied in *N*
places and silently drifted wherever one was missed. This library is the single owner of that enumeration.
`scripts/testing/export_docs_formats.sh` and `scripts/gates/cm_docs_composite_sync.sh` both **source it** and
never re-list a class themselves (§11.4.28 reuse; §11.4.227 extend-don't-duplicate).

The eight classes:

| # | Class | Anchor |
| --- | --- | --- |
| 1 | `docs/Issues.md` | §11.4.12 / §11.4.15 / §11.4.16 |
| 2 | `docs/Issues_Summary.md` | §11.4.12 |
| 3 | `docs/Fixed.md` | §11.4.53 |
| 4 | `docs/Fixed_Summary.md` | §11.4.53 |
| 5 | `docs/CONTINUATION.md` | §12.10 |
| 6 | `README.md` | §11.4.57 / §11.4.59 |
| 7 | `docs/**/Status.md` | §11.4.45 |
| 8 | `docs/**/Status_Summary.md` | §11.4.56 |

Classes **1–6 are fixed**; classes **7–8 are discovered** at run time, because new integrations land per phase.
That discovery is why a shell *function* owns the set rather than a static list.

## Prerequisites

- `bash`, `find`. **No** python, **no** git, **no** network — the library must be usable from a gate running
  anywhere.
- The caller supplies a **project root** (the repository whose documentation is being bound).

## Usage examples

```bash
. scripts/lib/doc_class_set.sh

# every EXISTING class instance, absolute, deduped, stable order (fixed 1..6 then the sorted Status fleet)
doc_class_instances /path/to/project

# the FIXED classes that are absent (so a missing class is reported, never dropped from a count)
doc_class_missing_fixed /path/to/project

# the .html and .pdf sibling paths of a class instance
doc_sibling_paths /path/to/project/docs/Issues.md      # -> ".../docs/Issues.html<TAB>.../docs/Issues.pdf"

# one human-readable line for a report
doc_fleet_summary /path/to/project
# fixed-classes 6 present / 0 absent; discovered Status fleet 14 file(s)

# the fixed set itself, as paths
doc_class_fixed_paths /path/to/project
```

## Exit codes / return values

All functions print to stdout and return 0 on success. None writes to disk.

| Function | Output / contract |
| --- | --- |
| `doc_class_fixed_paths ROOT` | the six fixed candidate paths, one per line (whether or not they exist). Requires `ROOT` (`${1:?}`) |
| `doc_class_instances ROOT` | every **existing** instance, absolute: fixed 1–6 filtered to `-f`, then `find ROOT/docs` for `Status.md` / `Status_Summary.md`, `LC_ALL=C sort`ed |
| `doc_class_missing_fixed ROOT` | the fixed paths that do **not** exist |
| `doc_sibling_paths MD` | one line `<base>.html<TAB><base>.pdf` |
| `doc_fleet_summary ROOT` | one line: `fixed-classes N present / M absent; discovered Status fleet K file(s)` |

A missing required argument aborts with a shell error naming the function (`${1:?…}`), which is deliberate: a
silent empty root would scan the wrong tree.

## Edge cases

- **`ROOT/docs` absent** — classes 7–8 contribute nothing and `doc_fleet_summary` reports `0 file(s)`; the fixed
  classes are still listed, so "no docs directory" and "no fleet" are distinguishable by the fixed counts.
- **A missing fixed class** is reported by `doc_class_missing_fixed` rather than simply absent from
  `doc_class_instances`. This is the §11.4.201(6) discipline: an **empty** instance list and a **clean** instance
  list must not look identical.
- **Order is stable by construction** — fixed 1–6 in declaration order, then the fleet `LC_ALL=C sort`ed — so a
  diff of two runs is meaningful and a gate can compare lists directly.
- **`find` errors are suppressed** (`2>/dev/null`) so an unreadable subdirectory does not abort the enumeration;
  the file simply does not appear, and `doc_class_missing_fixed` still reports the fixed set independently.
- **`doc_sibling_paths` assumes a `.md` suffix**; for input without `.md` it appends `.html`/`.pdf` to the whole
  string, which is why callers pass a class instance path.
- **A class instance that exists but is not a regular file** (a directory named `Status.md`) is excluded by the
  `-f` filters.

## Internal behaviour

1. `doc_class_fixed_paths` prints the six root-relative paths. It is a *function*, not a variable, precisely so a
   caller can ask "which fixed classes are missing?" without confusing an absent file with a non-class path.
2. `doc_class_instances` consumes that list through a `while read` loop and keeps only `-f` entries, then appends
   the discovered fleet from one `find` over `${root}/docs` matching both `Status.md` and `Status_Summary.md`.
3. `doc_class_missing_fixed` consumes the same list and keeps only the entries that are **not** `-f`.
4. `doc_fleet_summary` counts present/absent across the fixed list and counts the fleet with `find … | wc -l`
   (trimmed with `tr -d ' '`), then formats one line.

## Related scripts

- `scripts/formats_export_lib.sh` — the ONE formats switch (html/pdf), a sibling single-owner library.
- `scripts/testing/export_docs_formats.sh` — the exporter that sources this set.
- `scripts/gates/cm_docs_composite_sync.sh` — the §11.4.60 parity gate that sources this set.
- `docs/scripts/export_docs_formats.md`, `docs/notes/export-toolchain.md` — the long-form documentation.
- Composition: §11.4.12, §11.4.53, §11.4.56, §11.4.59, §12.10, all bound by §11.4.60 (the composite).

## Last verified

2026-12-04 — `bash -n scripts/lib/doc_class_set.sh` → exit 0 (a library: sourced, not executed).

Behaviour a reader can repeat in this checkout:

```bash
bash -c '. scripts/lib/doc_class_set.sh; doc_fleet_summary "$PWD"; \
  echo "--- missing fixed ---"; doc_class_missing_fixed "$PWD"; \
  echo "--- sibling of Issues ---"; doc_sibling_paths "$PWD/docs/Issues.md"'
```

Expected: the `fixed-classes N present / M absent; discovered Status fleet K file(s)` line, then the absent fixed
classes (none if all six exist), then the `…/docs/Issues.html<TAB>…/docs/Issues.pdf` line.
