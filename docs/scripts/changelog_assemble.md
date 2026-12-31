# changelog_assemble — guide

| Field | Value |
| --- | --- |
| Revision | 1 |
| Created | 2026-12-31 |
| Last modified | 2026-12-31T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Fragment format](#fragment-format)
- [Exit codes / failure contract](#exit-codes-failure-contract)
- [Release integration](#release-integration)
- [Evidence and limits](#evidence-and-limits)
- [Related scripts](#related-scripts)

Fragments directory: [`changelog.d/`](../../changelog.d/README.md). Source: `scripts/release/changelog_assemble.py`. Tests: `tests/release/test_changelog_assemble.sh`.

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
| `0` | ok (apply is idempotent) |
| `1` | invalid or duplicate fragment, stale block, damaged markers, or not exactly one Unreleased section |
| `2` | BLIND: no fragments (an empty set is never read as an empty changelog), or usage / IO error |

## Release integration

`scripts/release/release_all.sh` runs `apply` before `changelog_edit.py promote` (so the promotion collapses the
fragments into the release entry) and `consume` after it. An invalid fragment refuses the release; no `changelog.d/`
or an empty one changes nothing. `config/delivery.conf` still lists `CHANGELOG.md` as a shared single file, because
the release itself and hand edits still touch it; a change that uses a fragment does not.

## Evidence and limits

See the pull request body for the measured figures. The assembled output is NOT claimed byte-equal to the existing
hand-written CHANGELOG sections: history was never written in fragments. `config/generated_artifacts.tsv` does not
declare `CHANGELOG.md`, which is only partly generated. The S5 dependency of the plan (the twin rule) is moot
after the S5 drop: the tool never reads or writes twins.

## Related scripts

[`changelog_edit`](changelog_edit.md), [`render_release_entry`](render_release_entry.md), [`release_all`](release_all.md).
