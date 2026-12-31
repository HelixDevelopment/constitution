# changelog_edit — guide

| Field | Value |
| --- | --- |
| Revision | 2 |
| Created | 2026-12-05 |
| Last modified | 2026-12-31T13:21:30Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage](#usage)
  - [Heading match rule (exact tag, never a prefix)](#heading-match-rule-exact-tag-never-a-prefix)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified date](#last-verified-date)

Source: `constitution/scripts/release/changelog_edit.py` (167 lines).
Tests: `tests/release/`.

## Overview

CHANGELOG surgery for the release engine: promote a release and open the next cycle.

**Why it exists (measured 2026-12-04, from the docstring):** [`tag_and_release`](tag_and_release.md)
refuses to tag unless the **first** `##` heading of the tagged CHANGELOG starts with the tag. The
Constitution's changelog keeps older prose above its release headings, so a promotion that edits the
heading "wherever the Unreleased heading happens to be" leaves an older release first and **the tagger
refuses**.

This tool guarantees the structure the tagger requires, and it is **idempotent** so a re-run after a
partial failure cannot duplicate a heading.

## Prerequisites

- `python3` (standard library).

## Usage

```sh
changelog_edit.py promote  <changelog> <tag> <label> <handover-tag> <date>
changelog_edit.py handover <changelog> <handover-tag> <date>
```

`promote` collapses the bodies of any existing `## <tag>` and `## Unreleased` sections into **ONE**
release section placed as the first `##` heading, and puts the next-cycle `## Unreleased` section
immediately after it so the tag stays first.

### Heading match rule (exact tag, never a prefix)

`promote` owns a heading only when its text **is** `<tag>` or `Unreleased`: the text equals the name, or the
name is followed by whitespace and then one of the separators `—` (em dash), `–` (en dash), `-` (hyphen) or
`(`. So `## v74 — date — label`, `## v74 - rel`, `## v74 – rel` and `## v74 (final)` are owned and collapsed.
Anything else is a different heading and is left untouched: `## v74-pre-2`, `## v74-pre-1` (no whitespace
before the suffix), `## v74 is great` (a word, not a separator) and `## Unreleasedish thing`. `handover`
uses the same rule for `Unreleased`. Before this rule (a `startswith` match) promoting `v74` deleted the
`-pre-N` headings and folded their bodies into the V74 section.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | the required structure now holds (possibly unchanged) |
| non-zero | refused — the file could not be brought to a valid structure |

## Edge cases

- **Idempotency is the safety property.** A release run can fail after the promotion and be re-run;
  running `promote` twice must produce a byte-identical file, not two release headings. Duplicate
  headings then make "the first `##` heading" ambiguous, and the tagger's own rule becomes
  unsatisfiable.
- **Older prose above the headings is preserved.** The tool moves the release heading to the top; it
  does not delete the historical preamble that documents it.
- Collapsing a pre-existing `## <tag>` section matters after a partial failure: the retry must merge
  into the section it already created rather than create a second one.
- `handover` is separate so the next cycle can be opened without a release being promoted — the two
  operations are independent and the combined form is a convenience.

## Internal behaviour

Parse the file into a leading prose block plus `##` sections → locate the target and Unreleased
sections → merge bodies → emit release section first, then Unreleased → write atomically.

## Related scripts

- [`tag_and_release`](tag_and_release.md) — the consumer whose preflight defines the required shape.
- [`release_all`](release_all.md) — the orchestrator that calls the promotion.
- [`render_release_entry`](render_release_entry.md) — renders the entry body from facts.

## Last verified date

2026-12-05 — docstring rationale, usage and the idempotency claim read at this revision. Not
executed.
