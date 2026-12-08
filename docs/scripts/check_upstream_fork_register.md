# check_upstream_fork_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 4 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T16:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What is checked](#what-is-checked)
- [Exit codes](#exit-codes)
- [Edge cases and limits](#edge-cases-and-limits)
- [Related files](#related-files)

Source: `scripts/upstream_forks/check_upstream_fork_register.py`.

## Overview

Checks the third-party candidate register (`docs/third_party/upstream_fork_register.md`) and the machine
fork register (`docs/dependencies/upstream_forks.tsv`) so that neither can claim what the repository does
not hold. The fork-register schema is read from the §11.4.305 anchor at run time: the script carries no
copy of the clause (F) vocabularies or row-field list. When the anchor text takes a shape the parser does
not know, that part is BLIND, never a guess.

## Prerequisites

- `python3` (standard library only) and `git`.
- The register, its citation manifest (`docs/third_party/upstream_fork_register.sha256`), the item
  database `docs/workable_items.db`, and a `Constitution.md`. Until §11.4.305 lands on `main` the anchor
  part is BLIND; pass `--anchor` with a copy that has it to check that part too.
- Network access to github.com for the upstream probes, or `--offline`.

## Usage examples

```bash
# full check, anchor taken from this repository (BLIND while §11.4.305 is not on main)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py

# anchor from another checkout (read-only), offline
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --anchor /path/to/Constitution.md --offline

# after a deliberate evidence change: print the manifest the cited content needs (writes nothing)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --offline --print-manifest
```

Paths given relative are taken from `--repo` (default: the git top level of the current directory).

## What is checked

1. Controls first: the register's own path with a line range resolves; a fabricated path does not; the
   database has items and lacks a fabricated id; with network, `git/git` answers and a fabricated
   repository does not. A failed control gives BLIND. The anchor is reported too; when it is absent or
   unparseable, every other check still runs (any failure there gives FAIL, otherwise BLIND).
2. Recognition is fail-closed: a shape the checker reads is either checked or refused with a FAIL that
   names it. The register table is the one `| ID |` header, its separator (same cell count), and every
   line up to the first blank line; each of those lines must be a row whose ID cell is exactly
   `TP-<digits>` (a line without a leading `|` is still a table line). Any other line there fails; a line
   elsewhere whose first table cell reads as a TP id after Unicode NFKC, emphasis and dash folding fails;
   HTML table or link markup fails; invisible characters (zero-width, BOM, soft hyphen) and look-alike
   slashes anywhere, and look-alike dashes or no-break spaces in table lines, fail.
   Evidence: each `;`-separated item of an Evidence cell, taken whole, is a normalised
   repository-relative path (no bare name, no `.` or `..` segment, no absolute path, no `~` range) to a
   tracked file, or a glob that matches at least one tracked file (`*` never crosses a `/`; a glob cannot
   carry a range); a line range satisfies `1 <= start <= end <=` the file's line count. Free text and an
   empty item fail.
   Prose: outside the Evidence cells and the "Licence sources" and "External names" rows, every word that
   holds a `/` (emphasis and trailing punctuation removed) must be a URL with a scheme;
   `github.com/OWNER/REPO`; a path under a top-level tracked directory, resolved like an Evidence item and
   hashed (a word ending in `/` must be a tracked directory; a register input -- register, manifest, TSV,
   database, anchor, this script at its own path -- is resolved but never hashed and never cited with a
   line range); a `./` or `../` path resolved from the register's directory to a tracked file or
   directory; or a token declared in "External names". Anything else fails. A bare word equal to the name
   of a tracked file in the directory of a cited file fails (the noun SHA256SUMS excepted). Inline links
   (with or without a title, `<...>` targets included), reference definitions and images must parse and
   reach a tracked file; a `#fragment` link must name a heading of the register; a reference label used
   must be defined.
   External names: each entry holds a `/`, is not a URL or github.com path, does not start with a tracked
   top-level directory, `./` or `../`, and is used in the register. Entries are declared, not verified.
3. Citation manifest: one `<sha256>  <token>` line per cited file or cited line range (globs expanded;
   the declared licence sources, the prose citations and the TSV evidence paths included). A cited token
   without an entry, a changed hash, a duplicate entry and an entry nothing cites all fail. Every
   SHA256SUMS between a cited file and the repository root that lists the file must agree with it, and a
   cited file with a SHA256SUMS above it must be listed by at least one of them. A SHA256SUMS name is read
   the way `sha256sum -c` reads it: a leading `*` and leading `./` removed, nothing else; a name with an
   empty, `.` or `..` segment lists nothing (no path normalisation).
4. Rows: one table header; unique row ids; the same cell count as the header; exactly one item per row,
   in the database, not shared; the item's description binds it to the row (`Register row: TP-NN in
   <register path>`), and every item bound to a row of this register has that row (a deleted or swapped
   row fails); the Reproduction cell equals `<reproduction_state>` or `<reproduction_state> (surface
   <reproduction_surface>)` and the Investigation cell equals `investigation_state`, in full.
5. Licences: the lead of each Licence cell (everything before the first `;` or `(`, so
   `MIT OR GPL-3.0` is compared whole) equals the licence the declared "Licence sources" give for EVERY
   upstream the row names (an SPDX id; a `NOASSERTION` answer is classified from the recorded first lines of the
   LICENSE file); sources that disagree on one repository fail.
6. TSV: the register's "Fork pins" count (ASCII digits, no leading zero) equals the TSV row count; each `# field <column> = <phrase>`
   line names a header column; header columns are unique; each data row's item is in the database and is
   an item of a register row, and its upstream URL (trailing `/` and `.git` removed) is that register
   row's first github.com upstream; its evidence path names one whole tracked file without a glob, its
   sha256 matches, and the file is a cited file of the manifest. With the anchor: every column maps to
   a phrase of the clause (F) row-field list and nothing of the list is left unmapped; each vocabulary
   value is in the anchor's set (`-` allowed except for the lifecycle state); no row is `security-private`.
   Every TSV cell holding `github` or `://` must be an `https://github.com/OWNER/REPO` URL (optionally
   `.git`, `/pull/N`, `/issues/N`, `/commit/<sha>`), with github.com as the whole host. Every such URL in
   a column other than `upstream_url` (`fork_url`, `upstream_ref`, ...) must appear, with host and name
   boundaries, in the row's evidence file (offline binding); with no valid evidence file it fails.
7. Upstream: every token of an Upstream cell must be `github.com/OWNER/REPO` (optionally `https://`),
   github.com being the whole host (`evil-github.com/...` and `github.com.example.io/...` fail). Online,
   every distinct repository named by an Upstream cell or by ANY TSV cell (the fork URL included) is
   probed with an anonymous, read-only `git ls-remote --heads` (timeout `--timeout`, default 30 s); an
   empty answer is NOT-FOUND, a timeout gives BLIND. Offline, the anchor-absent BLIND verdict and the
   PASS-OFFLINE verdict both say that upstream reachability was not checked.

## Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every check passed, upstream probes included |
| 1 | FAIL | at least one unresolved or inconsistent token |
| 2 | BLIND | a control failed, a source is unreadable, the anchor is absent or unparseable (every other check passing), or a probe timed out |
| 3 | PASS-OFFLINE | every local check passed; upstream reachability was not checked (`--offline`) |
| 64 | usage | bad arguments |

`--print-manifest` exits 0 after printing (or 2 when a control fails); it is not a check.

## Edge cases and limits

- It proves that cited content has not changed since the manifest was recorded and that states match
  the database; it does not prove that a cited line says what the row claims. That stays a review task.
- The manifest is written by a person after review (`--print-manifest` output); the checker never writes
  it. A manifest regenerated together with a tampered file passes unless a SHA256SUMS above that file
  lists it (SHA256SUMS files are not regenerated by this script). For a cited file outside every
  SHA256SUMS (for example under `docs/findings/`) the manifest diff in review is the only guard. The
  PASS-OFFLINE verdict line says so.
- Offline, a TSV GitHub URL is bound only to text in its evidence file: a fork URL fabricated together
  with matching evidence text passes offline and is caught online (probe) or in review. The probe proves
  that a repository answers, not that a pull request or commit named in a URL exists.
- N10 and N13 of the round-3 reviewer still hold (measured in round 4, see
  `docs/qa/third_party_register_2026_12_07/runs_round4/reviewer_harness.txt`): a cited file outside every
  SHA256SUMS changed together with its manifest line, and a row deleted together with its item binding
  and manifest lines, pass offline; review of the manifest and database diff is the guard.
- The TSV checks run on real data only when the TSV has rows; today it has none, so they are proven on
  the hermetic fixture only (online mode with a git double on PATH, never the network).
- Prose words are split on whitespace and markdown punctuation; a path split across two lines is two
  words. "External names" are a reviewer's declaration: the checker verifies only that each is used and
  is not a repository path. The fragment of a link into another file is not checked.
- "This script" is recognised as a register input by its own repository-relative path. Run from a
  copy outside the repository, a prose mention of the script path is read as a citation and fails
  (fail-closed); run the copy inside the repository at its own path.
- A path under a `third_party/` segment is skipped by some gates of this repository; this script lives
  in `scripts/upstream_forks/` for that reason.
- The database is opened read-only (SQLite URI `mode=ro`). Messages show repository-relative paths.

## Related files

- Test: `scripts/upstream_forks/tests/test_check_upstream_fork_register.sh` ([guide](test_check_upstream_fork_register.md))
- Real-register test: `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh` ([guide](test_real_upstream_fork_register.md))
- Citation manifest: `docs/third_party/upstream_fork_register.sha256`
- Paired mutation evidence: `docs/qa/third_party_register_2026_12_07/runs_round4/` and
  `docs/qa/third_party_register_2026_12_07/runs_round5/` (code mutants, reviewer CM mutants, row
  mutants with checker doubles, data mutants of the real register)
- Row judged by the full-suite runner: `scripts/upstream_forks/tests/test_real_row_judged.sh` ([guide](test_real_row_judged.md))
- Register: `docs/third_party/upstream_fork_register.md`; TSV: `docs/dependencies/upstream_forks.tsv`
