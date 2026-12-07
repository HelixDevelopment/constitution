# cm_readme_doc_link_section_present.sh

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T18:30:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The `CM-README-DOC-LINK-SECTION-PRESENT` gate for **§11.4.57** — the first of the anchor's four
pre-build gates. §11.4.57 makes the project README the canonical index of every tracked-items and
status document, and states this gate's contract verbatim: *"README.md contains the literal
`Tracked-Items` heading AND both section markers (`<!-- doc-link-section:begin -->`,
`<!-- doc-link-section:end -->`)"*.

| Id | Class | Asserts |
| --- | --- | --- |
| `C1` | structural | `README.md` exists at the root |
| `C2` | structural | a markdown heading contains the literal `Tracked-Items` |
| `C3` | structural | the begin marker occurs **exactly once** |
| `C4` | structural | the end marker occurs **exactly once** |
| `C5` | structural | the markers are ORDERED (begin line < end line) — an inverted or coincident pair bounds no replaceable region, so `update_readme_doc_links.sh` could not regenerate it |
| `C6` | structural | the region between the markers carries a table header row declaring all six §11.4.57 columns (`Document`, `Last modified`, `Revision`, `Markdown`, `HTML`, `PDF`) |
| `C0` | instrument | control needle: the marker and heading instruments are certified on a synthetic sample before any absence is reported |

`C3`/`C4` require exactly one occurrence rather than "at least one" because the generator replaces the
text between the FIRST begin marker and the FIRST end marker: a duplicate marker silently steals or
extends the replaced region.

## Prerequisites
- `bash`, `grep`, `awk`, `sed`, `mktemp`.
- A project root holding `README.md` (default: the repository this script lives in).

## Usage examples
```bash
# the pre-build check
bash scripts/gates/cm_readme_doc_link_section_present.sh

# another project root
bash scripts/gates/cm_readme_doc_link_section_present.sh --root /path/to/project

# quiet (PASS lines suppressed; FAIL/BLIND always print)
bash scripts/gates/cm_readme_doc_link_section_present.sh --quiet
```

## Edge cases
- **Missing README** → `C1` FAILs (exit 1). §11.4.59 makes the README an always-present document, so
  its absence is a violation, not a reason to skip.
- **Markers present but unordered** → `C5` FAILs; `C6` is then not evaluated (there is no region).
- **Table uses different column wording** (`Last Modified`, `last modified`) → `C6` FAILs: the gate
  compares trimmed cell text exactly, as §11.4.57 names the columns.
- **A second `Tracked-Items` heading** elsewhere in the README is tolerated (`C2` asks for the
  literal, not for uniqueness); only the markers must be unique.
- **The gate is BLIND, not failing, when its instruments cannot see**: a regex that silently stops
  matching would otherwise report "the section is absent" on a perfect tree (§11.4.201(6) FALSE-NULL).

## Internal behaviour
1. Creates a `mktemp -d` and writes a synthetic `NEEDLE.md` carrying one of each expected token.
2. Runs the SAME `grep` invocations used on the real README against the needle; any miss → exit 2
   (`BLIND`) before a verdict is produced.
3. Evaluates `C1`…`C6` in order, printing one line per check, then a summary; `FAILN` drives the exit
   code. No file is written outside the scratch directory.

## Related scripts
- `scripts/gates/cm_readme_doc_link_section_present_mutation_test.sh` — the paired §1.1 meta-test
  (7 golden cases, 4 mutants, all caught).
- `scripts/testing/update_readme_doc_links.sh` — the generator that replaces the marked region.
- Sibling gates of the same anchor, still owed and separately registered:
  `CM-README-DOC-LINK-ROWS-COMPLETE`, `CM-README-DOC-LINK-FRESHNESS`.
- `scripts/gates/lib_badge_row.sh` + the §11.4.259 badge family — a different README contract (badge
  row placement), deliberately not duplicated here.

**Last verified:** 2026-12-06 — gate exit 0 on this repository; mutation test `SUMMARY pass=12 fail=0`,
`MUTATION PAIR VALID`.
