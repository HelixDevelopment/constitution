# release_changelog.py — exhaustive, git-derived release log generator

| Field | Value |
| --- | --- |
| Revision | 3 |
| Created | 2026-12-04 |
| Last modified | 2026-12-15T00:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [Edge cases](#edge-cases)
- [Internal behaviour](#internal-behaviour)
- [Related scripts](#related-scripts)
- [Last verified](#last-verified)

Companion guide for `scripts/release/release_changelog.py` (§11.4.18).

## Overview

`release_changelog.py` generates the change log for one release tag **from git history**, so the document is
verifiable and re-derivable by anyone instead of being written from memory.

It exists because of a measured failure: the v73.7 release shipped a **49-byte "log"** — a heading and nothing
else — and `docs/changelogs/`, the directory §11.4.41 names for `<tag>.md`, was empty. A hand-written release
log is a §11.4.6 bluff risk; a log derived from the commit range cannot silently omit a commit without the
range also being wrong.

Everything in the output is derived from git. Nothing in it is invented:

| Section | What it contains |
| --- | --- |
| Header table | the tag, its full commit hash, its commit date, the previous tag in the same line, the commit count, and the diffstat footprint |
| `## Changes by type` | the commits grouped by conventional-commit type (`Features`, `Fixes`, `Performance`, `Refactoring`, `Documentation`, `Tests`, `Build`, `CI`, `Chores and maintenance`, `Style`, `Reverts`), plus `Other changes` for subjects with no conventional prefix; `feat(scope):` renders the scope as `**scope**: …` |
| `## Full commit list` | **every** commit in the range — short hash, author date, subject — newest first |
| `## Verification` | the exact commands that reproduce each figure in the document |

Exit codes: `0` written, `1` nothing to do (tag absent), `2` usage or git error.

## Prerequisites

- `python3` (3.8+; verified on 3.14.4) — standard library only, no third-party imports.
- `git` on `PATH` (verified on 2.53.0). The repo must contain the tag being logged, and annotated or
  lightweight tags both work.
- The tag's history must be present locally. A shallow clone that lacks the previous release will produce a
  range starting from the nearest *available* tag — that is a property of `git describe`, not of this tool.
- No network access is used, and no credentials are read.

## Usage examples

Generate a log to stdout (the default when `--out-dir` is absent):

```bash
python3 scripts/release/release_changelog.py . v1.1.0 --print
```

Write `docs/changelogs/<tag>.md` (the §11.4.41 location), creating the directory if it does not exist:

```bash
python3 scripts/release/release_changelog.py . v1.1.0 --out-dir docs/changelogs
# prints: docs/changelogs/v1.1.0.md
```

Write the file **and** echo the body to stdout (both flags together):

```bash
python3 scripts/release/release_changelog.py . v1.1.0 --out-dir docs/changelogs --print
```

Reproduce the document's own claims, using the commands its `## Verification` section prints:

```bash
git rev-parse v1.1.0^{commit}
git log --oneline v1.0.0..v1.1.0 | wc -l
git diff --shortstat v1.0.0..v1.1.0
python3 scripts/release/release_changelog.py . v1.1.0 --print | diff - docs/changelogs/v1.1.0.md
```

The last line is the determinism assertion: two derivations of the same range must be byte-identical
(§11.4.50). Verified — two independent `--out-dir` runs and a `--print` run produced identical bytes.

## Edge cases

| Case | Observed behaviour |
| --- | --- |
| **No previous tag** (the first release in a line) | the Previous release row reads `none (first release in this line)`; the range is the whole history reachable from the tag (`git log <tag>`), and the Verification section accordingly prints `git log --oneline <tag>` and `git diff --shortstat <tag>^!`. |
| **A tag with no commits of its own** | **Not reachable through the CLI, and this surprises people.** `previous_tag()` searches from `git describe --abbrev=0 --tags <tag>^` — the tag's *parent* — so the previous release is never the tag's own commit, and every range therefore contains at least the tag's own commit. Measured across six tags in a fixture repository: the `_No commits between the previous release and this tag._` wording appeared zero times for every tag. The branch exists defensively (and would fire if `git log` ever returned nothing), but do not expect a 0-commit log. Concretely: tagging a commit that another tag already points at reports the nearest **ancestor** tag and a range of **1** commit, and that ancestor — not the sibling tag — is named as the previous release. |
| **A tag name containing `/`** (e.g. `release/2.0`) | the tag is accepted and the slash is flattened in the filename: `release_2.0.md`. No subdirectory is created, so `docs/changelogs/` stays flat and no nested path can be produced from a tag name. The heading and the Verification block keep the real tag name. |
| **Output directory missing** | created, including nested segments (`--out-dir a/b/c` works). The tool prints the path it wrote. |
| **`--out-dir` containing `..`** | refused with exit `2`. The tool must not be usable as a write primitive pointing outside the caller's tree. |
| **A subject with markdown-special characters** | **A vertical bar (`U+007C`) is escaped to a backslash-pipe inside the full-commit table** — verified: a subject carrying two bars renders as a 3-column row with 4 unescaped delimiters and 2 escaped bars. **Everything else passes through verbatim** — backticks, `*`, `_` are *not* escaped. A subject containing a backtick or `*` therefore renders as code/bold in a markdown viewer. This is a recorded limitation, not a defect: escape-before-render if a subject is expected to carry those characters, but note that the grouped bullet list keeps every subject raw by design. |
| **A tag that does not exist** | exit `1` with `release_changelog: no such tag: <tag>` on stderr. |
| **An unknown flag, or no arguments** | exit `2`, with `unknown argument '<flag>'` (or the usage doc) on stderr. |
| **A path argument that is not a directory** | exit `2` with `not a directory: <path>`. |

## Internal behaviour

1. `tag_exists()` resolves `refs/tags/<tag>`; absence short-circuits to exit `1` before any git work.
2. `previous_tag()` runs `git describe --abbrev=0 --tags --match '<line>[0-9]*' <tag>^` — the nearest **ancestor**
   tag of the same release line, deliberately excluding the tag itself so a re-run after a tag move cannot silently
   produce an empty range. The line is the tag's text before its first digit (`helixconstitution-v` for
   `helixconstitution-v74-pre-2`), with wildmatch metacharacters escaped. Without the `--match`, a nearer `backup/*`
   snapshot or another prefix's tag was named the previous release (review O-3, CON-PENDING-V74-PRE-N). A tag with no digit has no
   line and keeps the unscoped lookup.
3. `parse_commits()` reads one record per commit via a `%H%x1f%s%x1f%b%x1f%aI%x1e` format (unit separator
   between fields, record separator between commits) so subjects and bodies containing newlines survive intact.
4. `classify()` matches `^(type)((scope))!?: rest`; a recognised type indexes into `GROUPS`, an unrecognised
   one falls back to `Other changes` with the raw subject preserved.
5. `build()` assembles the header table, the per-type sections, the exhaustive commit table (subject escaped for
   the table only) and the Verification block. The footprint line is omitted when `git diff --shortstat` is empty.
6. `main()` parses arguments strictly, refuses `..` in the output path, and writes atomically per file. With both
   `--out-dir` and `--print` it writes the file and emits the body rather than the path.

Determinism comes from the fact that every input is a fixed git object: no clock, no environment, no ordering
nondeterminism. The `## Verification` block `diff`s a fresh derivation against the committed file, which is what
makes a stale or hand-edited release log detectable rather than merely suspected.

## Related scripts

- `scripts/release/changelog_edit.py` — edits the human-maintained `CHANGELOG.md` (promote/handover of the
  `Unreleased` heading). Different artefact, different guarantee: that tool guarantees *heading structure* for
  the tagger; this tool guarantees *commit completeness* for the release log. Companion guide:
  `docs/scripts/changelog_edit.md`; test: `tests/release/test_changelog_edit.sh`.
- `scripts/release/release_all.sh` / `scripts/release/ensure_release_shim.sh` — the release driver and its shim;
  `docs/scripts/release_all.md`, `docs/scripts/ensure_release_shim.md`.
- `docs/guides/releasing_a_project.md` — the end-to-end release procedure this tool feeds.
- `tests/release/test_release_changelog.sh` — the behavioural suite for this tool (55 assertions plus three
  paired mutations, §1.1).

## Last verified

**2026-12-04** — `bash tests/release/test_release_changelog.sh`: `total: PASS=55 FAIL=0`, `RESULT: PASS`,
suite exit `0`, on Python 3.14.4 / git 2.53.0. The suite builds its own throwaway fixture repository
(`mktemp -d` + trap cleanup, §11.4.287), authors two releases across six conventional types plus a
non-conventional subject and a pipe-bearing subject, and covers: tag/commit/date presence; previous-tag naming
for both the second release and the first-release wording; the commit count recomputed from
`git log --oneline <prev>..<tag> | wc -l` rather than hardcoded; subject exhaustiveness for the whole range;
real type grouping with leak checks in both directions; pipe escaping with exact escaped/unescaped delimiter
counting; `--out-dir` filename, non-emptiness and byte-identity across two runs; the `1` / `2` failure modes;
`--print` equalling the written file byte for byte; and the slash-tag, missing-out-dir, `..`-refusal and
same-commit-tag edge cases above.

Load-bearing proof (§1.1): the suite was run against mutated **copies** of the tool, and every mutation was
caught — dropping the full-commit-table rows (`9` assertions failed, suite exit `1`), no longer escaping the
table pipe (`4` failed), and silently truncating the range to one commit (`15` failed, the exhaustiveness
guarantee this tool exists for).
