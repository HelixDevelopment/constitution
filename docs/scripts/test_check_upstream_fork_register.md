# test_check_upstream_fork_register.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 6 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Usage](#usage)
- [Cases](#cases)
- [Exit codes](#exit-codes)
- [Related files](#related-files)

Source: `scripts/upstream_forks/tests/test_check_upstream_fork_register.sh` (wrapper) and
`scripts/upstream_forks/tests/test_check_upstream_fork_register.py` (the suite).

## Overview

Hermetic test of `scripts/upstream_forks/check_upstream_fork_register.py` after the structural
replacement (revision 6 of this guide). The shell file only runs the Python suite with the same
arguments. The suite copies the real tracked inputs (register, data files under `docs/third_party/`,
evidence directory, cited files, item database, checker and renderer) into a throw-away git repository,
adds a fixture §11.4.305 anchor, and runs the real checker against copies changed one defect at a time
(each case a separate copy). Online cases put a git double first on PATH: it refuses fetch, pull, clone
and push, answers `ls-remote` from `TP_FAKE_REPOS`, and can sleep for one repository; fake `sha256sum`
tools cover the absent, slow and always-accepting cases. No network is used; the scratch directory is
under `${TMPDIR:-/tmp}` and is removed on exit. A case's needle counts only on a line that is not an `ok`
line. A copy whose mutation cannot be built is a failed case. `CHECKER_UNDER_TEST=<path>` runs the cases
against another checker copy (used for RED runs and for the paired mutation run); `SOURCE_REPO=<dir>`
takes the inputs from another checkout.

## Usage

```bash
bash scripts/upstream_forks/tests/test_check_upstream_fork_register.sh
# one group only, scratch kept for inspection
bash scripts/upstream_forks/tests/test_check_upstream_fork_register.sh -k T11 --keep
```

## Cases

About 190 results (whole-suite run), in groups:

- G: the golden copy is PASS-OFFLINE (exit 3, never 0); the anchor section absent, or `--anchor` naming a
  missing file, is BLIND; a new real citation passes with a regenerated manifest and fails without one.
- T3: generated blocks: an edited cell, a deleted END marker, a block present twice, a line added inside a
  block, a whole block removed.
- T4: character set: no-break space, CR, tab, zero-width space (prose and a heading line), Cyrillic and
  minus-sign look-alikes of a TP id; T4p is a property test of the character rule over U+0000 to U+FFFF.
- T5: tables and markup: a second table, a blockquoted table, a row after the table, `|`, an HTML tag, a
  `<` alone, a backslash, an image, reference links, links to an absent heading or untracked path, an
  unmatched backtick.
- T6: metadata: an unknown key, a removed key, two rows swapped.
- T7: TP tokens and item ids: spaced, lower-case, letter O, trailing letter, unknown id; a fabricated item
  id; golden-FALSE controls with a real TP id and a real item id.
- T8: GitHub names: fabricated repository and issue URL, a bare path outside a span, a malformed
  `candidates.tsv` cell; T8u unit cases of `parse_github_repo` (`.` and `..` names, host suffixes).
- T9: citations: fabricated paths, bad line ranges, a glob that matches nothing, unused or badly typed
  external names, `..`, `.` and empty segments, manifest hash changed, unused manifest entry, a cited file
  changed without its manifest.
- T10 (online, git double): all present is PASS; one NOT-FOUND; a timeout is BLIND; the positive control
  missing is BLIND.
- T11: SHA256SUMS: wrong hashes in an ancestor file written three ways, a local extra line, BSD tag lines
  (with a wrong and with a correct hash), escaped, absolute and outside names, a symlink name resolving
  outside, an unlisted cited file, CRLF accepted; the tool absent, slow or accepting everything; T11u unit
  cases of `run_sums` (an improperly formatted line fails under `--strict`).
- T12: output sink: absolute `--db` and `--anchor`, an unreadable cited file, a forced exception and a
  block diff print no account segment; positive controls through `checker_test_entry.py` show the
  segment when the sink is bypassed; T12u unit cases of `redact`.
- T13: bindings and database: a binding removed, duplicated, or present in an unbound item; an item state
  change; the database absent or without its table (BLIND).
- B: line-range boundaries (the last line, one past it, line 0, a one-line range) and a SHA256SUMS name
  whose symlink resolves into a sibling directory sharing the name prefix.
- Y: the default-deny prose word grammar: HTML character references, a host name, a dotted name, a
  file name, `@` and `&` outside a code span fail; golden-FALSE words (`round-1`, `v1.6.7`, `Apache-2.0`,
  a section number) and an `&` inside a code span pass; code-span citations of a file name, a dotted
  source expression and a scoped package; lower-case TP and item ids; binding look-alikes in another
  item's description (hyphen form, without the file name, digit look-alikes) and a golden-FALSE scope
  line.
- TS: fork TSV rows: a valid row (control), an enum value outside clause (F), a security-private cell,
  an unknown item, an item that is a register row, cells or upstream not matching the register row, a
  look-alike host, an unbindable row, evidence that does not name the repository (and two golden-FALSE
  evidence files that do), unresolved or wrong-hash evidence, a duplicated field line.
- T11d: the same SHA256SUMS shapes (plain, binary marker, `./`, `//`, `/./`, `zz/..`, CRLF, a trailing
  blank line, a BSD tag, a wrong hash, an improper line) through GNU and uutils `sha256sum`: both must
  give one result; a missing tool is counted as a skip.
- F7: a `--db` directory name holding `#`, `?` or `%41` opens that file and creates no stray file.
- U: an unknown option and a removed option are usage errors (64); an unknown option or a bad value
  carrying an absolute path is printed through the sink.
- X (whole-suite runs only): the git double saw no fetch, pull, clone or push, and was really used.

## Exit codes

0 every case passed; 1 at least one case failed; 2 setup failed.

## Related files

- Checker guide: [check_upstream_fork_register.md](check_upstream_fork_register.md)
- Test entry: [checker_test_entry.md](checker_test_entry.md)
- Paired mutation run: `docs/qa/third_party_register_2026_12_07/tools/checker_mutations.py` (each checker
  or renderer mutant must make this suite fail; an equivalent mutant is replaced, never counted).
- RED and GREEN records: `docs/qa/third_party_register_2026_12_07/runs_structural/` (each names the suite
  and checker sha256 it was taken with).
