# changelog_assemble — guide

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T21:30:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Fragment format](#fragment-format)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Release integration](#release-integration)
- [Evidence and limits](#evidence-and-limits)
- [Known limits: duplicates](#known-limits-duplicates-follow-up-f2)
- [Related scripts](#related-scripts)

Fragments directory: [`changelog.d/`](../../changelog.d/README.md). Source: `scripts/release/changelog_assemble.py`. Tests: `tests/release/test_changelog_assemble.sh` (tool, 8+ paired mutations) and `tests/release/test_changelog_fragments_engine.sh` (the hook in `release_all.sh` on fixture repositories, with paired engine mutations).

## Overview

Speed wave S7 of `docs/superpowers/plans/2026-12-30-speed-waves-post-v74.md`. Every pull request that edits
`CHANGELOG.md` edits the same few lines, so concurrent pull requests conflict and land one at a time. A change adds
its own file under `changelog.d/` instead; the tool assembles those files into the `## Unreleased` section.

## Usage

```
changelog_assemble.py render  <dir>                print the assembled block
changelog_assemble.py check   <dir> [<changelog>]  validate; with a changelog also prove its block is current
changelog_assemble.py apply   <dir> <changelog>    write the block into the Unreleased section (atomic)
changelog_assemble.py consume <dir> <changelog>    delete only fragments whose text is already in the changelog
```

## Fragment format

`changelog.d/<item-lowercase>.md`: header lines `Section:` (one of Added, Changed, Fixed, Removed, Security,
Governance, Release engine, Docs, Tests) and `Item:`, a blank line, then the body (one change, rendered as one
bullet). The file name must equal the lowercased Item. Item and body are unique across fragments. Output order is
fixed (section order, then Item), so it never depends on file order. `apply` replaces only the text between its
two marker comments inside the Unreleased section and never touches hand-written text around them.

## Exit codes / failure contract

| Status | Meaning |
| --- | --- |
| `0` | ok (apply is idempotent; a fragment whose bullet is already inside a promoted marker block of a release section (or in hand text of Unreleased) is skipped, so a plain retry does not duplicate (but see Known limits: duplicates are possible in two documented cases); older hand-written release bullets never match, so a new fragment equal to an old bullet is still released) |
| `1` | invalid or duplicate fragment, stale block, damaged markers, or not exactly one Unreleased section |
| `2` | usage error |
| `3` | BLIND: no fragments (an empty set is never read as an empty changelog); a caller may accept it as "nothing to do" |
| `4` | IO error (unreadable or unwritable directory or changelog); never accepted as "nothing to do" |

`apply` and `consume` write atomically (temp file, fsync, rename), keep the file mode, and remove the temp file on failure.
`consume` deletes only fragments whose bullet lines appear as whole lines in the changelog outside the Unreleased marker
block, and strips the marker comments the promotion left inside released sections.

## Release integration

The hook in `scripts/release/release_all.sh` is **opt-in**: it runs only when the marker file `changelog.d/.assemble`
exists, so a consumer project that has its own `changelog.d/` (for example a towncrier-style one) is never touched. With the
marker it runs `apply` before `changelog_edit.py promote` (so the promotion collapses the fragments into the release entry)
and `consume` after it. Tool exit `3` (no fragments) changes nothing; any other non-zero exit (`1`, `2`, `4`) refuses the
release. A changelog without a `## Unreleased` section is not refused: nothing is assembled, and fragments already inside a promoted marker block in
it are consumed (`consume` rewrites the changelog first and deletes fragments only after that succeeded). `config/delivery.conf` still lists `CHANGELOG.md` as a shared single file, because the release itself and
hand edits still touch it; a change that uses a fragment does not.

**Staleness gate (deliberate loosening, S7 review F3).** The consuming release commit deletes `changelog.d/<name>.md` files.
So that a retry does not report the retest evidence STALE, `GENERATED_PATH_RE` (`release_all.sh`) and `EV_GENERATED_PATH_RE`
(`lib/evidence.sh`) now also allow exactly `changelog.d/<name>.md` (one path segment, `.md`). Every other path under
`changelog.d/` (the marker, scripts, sub-directories) still voids the evidence; `test_changelog_fragments_engine.sh` case E6
pins both lists.

## Evidence and limits

See the pull request body for the measured figures. The assembled output is NOT claimed byte-equal to the existing
hand-written CHANGELOG sections: history was never written in fragments. `config/generated_artifacts.tsv` does not
declare `CHANGELOG.md`, which is only partly generated. The S5 dependency of the plan (the twin rule) is moot
after the S5 drop: the tool never reads or writes twins.

## Known limits: duplicates (follow-up F2)

The tool does NOT promise "never duplicates"; it promises no silent loss. Two cases produce a visible duplicate:
(1) a fragment whose bullet equals a hand-written bullet in Unreleased is skipped by `apply` (the hand bullet is published)
and, once that hand bullet has moved on, the fragment text can be published again by a later release; (2) when `consume`
rewrote the changelog (markers stripped) but crashed before deleting the fragments, a retry of `apply` no longer sees the
promoted bullet inside a marker block and adds it to Unreleased again, so the next release lists it twice. Tests
`F2a` (the full cycle: apply, promote, consume, handover, apply gives two bullets) and `F2b` in `test_changelog_assemble.sh` pin both. A bullet that continues after a blank line (`- a`, blank, `  more`)
(also when the gap holds several blank or whitespace-only lines) is matched as a whole: a one-line fragment equal to its first paragraph is not taken for it (follow-up F1).

## Related scripts

[`changelog_edit`](changelog_edit.md), [`render_release_entry`](render_release_entry.md), [`release_all`](release_all.md).
