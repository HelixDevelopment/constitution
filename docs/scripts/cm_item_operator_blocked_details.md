# cm_item_operator_blocked_details.sh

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
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Declared NOT-CHECKED](#declared-not-checked)
- [Last verified](#last-verified)

## Overview
The `CM-ITEM-OPERATOR-BLOCKED-DETAILS` gate for **§11.4.21**, which makes `Operator-blocked` a
last-resort status carrying a four-part exhaustion audit on the item itself: *"Every `Operator-blocked` item
MUST carry `**Operator-Block-Details:**` within 8 non-blank lines of its heading stating WHAT (action) / WHY
(each exhausted alternative) / UNBLOCK CONDITION (observable signal) / WHO (contact or doc pointer)."*
A bare `Operator-blocked` status is the anchor's fake-blocked planning bluff: nothing records what is blocked,
what was already tried, or what would unblock it.

| Id | Class | Asserts |
| --- | --- | --- |
| `C0` | instrument | control needle: a synthetic tracker with one compliant block and one bare block must flag exactly the bare one |
| `C1` | structural | at least one tracker exists (neither ⇒ SKIP, exit 3) |
| `C2` | structural | the shared extractor sees items; zero items is BLIND |
| `C3` | semantic | every `Operator-blocked` item carries `**Operator-Block-Details:**` inside the window |
| `C4` | semantic | that line carries all four sub-facts, each with content: `WHAT:`, `WHY:`, `UNBLOCK:`, `WHO:` |

## Prerequisites
- `bash`, `python3` (3.8+), `mktemp`.
- `scripts/gates/lib/issues_item_blocks.py` — the shared tracker item-block extractor (§11.4.227: one parser, not four).

## Usage examples
```bash
scripts/gates/cm_item_operator_blocked_details.sh                  # the repository's own trackers
scripts/gates/cm_item_operator_blocked_details.sh --root . --quiet # CI form
scripts/gates/cm_item_operator_blocked_details.sh --warn-only      # a project whose backlog is not yet populated
scripts/gates/cm_item_operator_blocked_details.sh --window 12      # a tracker with deeper headers
```

## Edge cases
- **Zero `Operator-blocked` items** — PASS, and the summary says `0 subjects checked` so a clean result is never
  mistaken for an unread tracker.
- **No tracker at all** — SKIP (exit 3). `--issues` / `--fixed` name the trackers for a project that renamed them.
- **A free-text UNBLOCK list** — any content is accepted after the label; the gate checks presence and content,
  never the wording.
- **`--warn-only`** — the anchor's pre-population mode; it prints `WARN`, so the deferral is never silent.
- **Broken instrument** — if the auditor stops flagging a planted bare block, `C0` makes the gate BLIND (exit 2)
  instead of reporting a clean tracker (§11.4.201(6)).

## Internal behaviour
Reads the trackers through `issues_item_blocks.py` (windowed `**Field:** value` extraction), filters items whose
`Status` is exactly `Operator-blocked`, then validates the details line with a small Python auditor. It is
read-only over the project: the needle tracker lives in a `mktemp -d` removed on exit.

## Related scripts
- `cm_item_operator_blocked_details_mutation_test.sh` — the paired §1.1 mutation test (11 cases).
- `cm_item_reopened_details.sh` — the §11.4.34 sibling audit line, which §11.4.21's pattern mirrors.
- `cm_item_type_tracking.sh` / `cm_closure_vocab_type_aware.sh` — the other extractor consumers.

## Declared NOT-CHECKED
The gate proves the audit LINE exists and is well-formed. It does not judge whether the exhaustion was genuine
(§11.4.21's `Attempted: a — …; b — …` trail is a §11.4.142 review obligation), does not verify the named contact
exists, and does not re-evaluate the item's status.

## Last verified
2026-12-07 — gate PASS on this tree (2 `Operator-blocked` items, both fully populated); mutation test 11/11 GREEN.
