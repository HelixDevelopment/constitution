# issues_item_blocks.py

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-06 |
| Last modified | 2026-12-06T19:23:13Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)

## Overview
The **one** tracker item-block extractor behind three `§11.4` tracker gates: `CM-ITEM-TYPE-TRACKING`
(§11.4.16), `CM-CLOSURE-VOCAB-TYPE-AWARE` (§11.4.33) and `CM-ITEM-REOPENED-DETAILS` (§11.4.34). It lives here
once, by reference, because three gates walking a Markdown tracker with three hand-written parsers is the
"second implementation" §11.4.227 forbids and the drift §11.4.251 names.

The extractor decides exactly two things and nothing else:
1. **which lines are item headings** — a level-2..4 ATX heading whose first token is a stable ticket id
   (`.e.g. `## CON-083 — …` or `## [ATM-123] …``, §11.4.54); and
2. **which `**Field:** value` lines fall inside the audit WINDOW** — the anchors say "within eight
   NON-BLANK lines", so blank lines never consume the window.

Every verdict belongs to the calling gate. The extractor emits `id`, `line`, `heading`, the parsed `fields`
map and the raw `window`, so a gate can re-inspect anything it needs.

## Prerequisites
- `python3` (3.8+), standard library only (`argparse`, `json`, `re`, `sys`).
- A Markdown tracker whose item headings carry a ticket id. A different id shape passes `--heading-regex`.

## Usage examples
```bash
# the whole extraction, as JSON (one array of item objects)
python3 scripts/gates/lib/issues_item_blocks.py --file docs/Issues.md

# just the field lines, as `<line>\t<id>\t<Field>=<value>`
python3 scripts/gates/lib/issues_item_blocks.py --file docs/Fixed.md --format tsv | head

# a project whose headings use another ticket shape
python3 scripts/gates/lib/issues_item_blocks.py --file docs/Issues.md \
    --heading-regex '^#{2,4}[ \t]+\[?[A-Z]{2,12}-[0-9]{1,6}\]?(?:[ \t]|$)'

# a wider audit window (the anchors' own value is 8)
python3 scripts/gates/lib/issues_item_blocks.py --file docs/Issues.md --window 12
```

## Edge cases
- **Zero items extracted → exit 1**, never 0. A caller MUST treat that as BLIND (§11.4.201(6)): an
  instrument that sees nothing and a tracker with no items are indistinguishable, and a PASS from an
  instrument that saw nothing is the false null the anchors forbid.
- **A heading-like line inside prose** (`see ## CON-999 — not an item`) is not matched: the heading marker
  must start the line.
- **Structural section headings** (`## Items`, `## Counts by Type × Status`) carry no ticket id and are
  correctly skipped — measured 2026-12-06: 549/549 Issues.md and 71/71 Fixed.md h2 lines are items, and no
  non-item heading matched.
- **A duplicated `**Status:**` inside one window** keeps the FIRST value and leaves both lines visible in
  `window`, so the calling gate can see the duplicate instead of a silent overwrite.
- **A `**Field:**` line after the window** is not part of `fields`; padding with blank lines does not extend
  the window (blank lines are skipped, not counted).
- **`--window 0`** is refused (exit 2): the anchors' smallest meaningful window is 1.
- **A missing/unreadable file** → exit 2, with the reason on stderr; never an empty success.

## Internal behaviour
1. `FIELD_RE` matches `**Key:** value` with `Key` kept verbatim (no vocabulary is imposed here).
2. `DEFAULT_HEADING_RE` matches `^#{2,4}\s+[KEY-NNN]` (with or without brackets).
3. `parse_items` walks the file once: a heading opens an item; the next `window` non-blank lines are copied
   into `window` and parsed into `fields`; once the window closes, body prose is ignored until the next
   heading.
4. Output is JSON (default) or TSV; the exit code distinguishes "extracted" (0) from "saw nothing" (1).

## Related scripts
- `scripts/gates/cm_item_type_tracking.sh` + `..._mutation_test.sh` — §11.4.16 consumer.
- `scripts/gates/cm_closure_vocab_type_aware.sh` + `..._mutation_test.sh` — §11.4.33 consumer.
- `scripts/gates/cm_item_reopened_details.sh` + `..._mutation_test.sh` — §11.4.34 consumer.
- `docs/scripts/cm_item_type_tracking.md`, `docs/scripts/cm_closure_vocab_type_aware.md`,
  `docs/scripts/cm_item_reopened_details.md` — the consumer guides.

**Last verified:** 2026-12-06 — extracted 549 items from `docs/Issues.md` and 71 from `docs/Fixed.md`, every
one carrying `Status` and `Type`; the three consumer gates and their mutation tests are green on this tree.
