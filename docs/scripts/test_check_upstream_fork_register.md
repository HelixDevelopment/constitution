# test_check_upstream_fork_register.sh — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 9 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T12:00:00Z |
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
replacement (revision 7 of this guide). The shell file only runs the Python suite with the same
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

393 results (whole-suite run, round 6), in groups:

- G: the golden copy is PASS-OFFLINE (exit 3, never 0); the anchor section absent, or `--anchor` naming a
  missing file, is BLIND; a new real citation passes with a regenerated manifest and fails without one.
- T3: generated blocks: an edited cell, a deleted END marker, a block present twice, a line added inside a
  block, a whole block removed.
- T4: character set: no-break space, CR, tab, zero-width space (prose and a heading line), Cyrillic and
  minus-sign look-alikes of a TP id; T4p is a property test of the character rule over U+0000 to U+FFFF.
- T5: tables and markup: a second table, a blockquoted table, a row after the table, `|`, an HTML tag, a
  `<` alone, a backslash, an image, reference links, links to an absent heading or untracked path, an
  unmatched backtick (T5i requires the unmatched-run report itself, because the prose word grammar also
  refuses the stray backtick; without that, the round-3 mutation run's `unmatched_backtick_ok` survived).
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
  line; Y8d a file list naming the register's rows in an item not listed in `tp_mentions.tsv` fails.
- TS: fork TSV rows: a valid row (control), an enum value outside clause (F), a security-private cell,
  an unknown item, an item that is a register row, cells or upstream not matching the register row, a
  look-alike host, an unbindable row, evidence that does not name the repository (and two golden-FALSE
  evidence files that do), unresolved or wrong-hash evidence, a duplicated field line.
- T11d: the same SHA256SUMS shapes (plain, binary marker, `./`, `//`, `/./`, `zz/..`, CRLF, a trailing
  blank line, a BSD tag, a wrong hash, an improper line) through GNU and uutils `sha256sum`: both must
  give one result. Each `sha256sum` and `gnusha256sum` on PATH is identified by behaviour (the message
  for an unknown option: GNU getopt prints `unrecognized option`, uutils prints `unexpected argument`),
  never by its name; a self-check with three fake tools (getopt-like, clap-like, silent) must classify
  them as GNU, uutils and unknown. When the two implementations are not both present the differential is
  a skip.
- C (round 3): code-terms: `/`, no dot, a nested tracked directory name, a tracked file base name, an
  unknown upstream are refused; golden-FALSE `tp.x1` and `tpl.Execute` quoted in a cited file pass; a
  code-term quoted only inside a longer name, an npm-package and a url not quoted in a cited file fail.
- Z50-Z58 (round 3, the reviewer's attacks): a code-term `Constitution.md:99999`, the citation of it as a
  repository file with a range, a declared upstream-path never hiding a repository file, a `#` part on a
  repository file, a fabricated evidence-file-shaped code-term, host-name, TP-id, `://` and `:N` shaped
  code-terms; an upstream-path named like a root file used bare is unused, its qualified form passes, the
  qualified form under another repository or for an undeclared file fails.
- E (round 3): item ids and TP ids in code spans (`CON-424242`, `TP-10`, `TP.10`, `tp-10`, a lower-case
  `con-424242`, also inside a generated block); golden-FALSE `tp1` and an existing item id in a code span.
- W (round 3): the binding default deny: five word orders of a row mention (W1-W4b) and a bare
  `see TP-01` (W4c) in an unlisted item fail; a bound item naming another row or its own in a non-canonical form fails, naming its
  own row again passes; a listed item naming a row non-canonically, a row that does not exist, or holding
  a binding line fails; `tp_mentions.tsv` entries for a missing item, a row's item or listed twice fail;
  CON-2012 removed from the list fails; the list absent is BLIND, with a wrong header or untracked fails.
- D, Z30-Z42b (round 3): free-text claims: detached `:N` with no citation, beyond the file, descending,
  after a URL or a code-term fail (golden-FALSE within the file); `#N` not quoted, or quoted only as a
  prefix, fails (golden-FALSE quoted); a section number with no heading, or a heading only as a prefix,
  fails (golden-FALSE with a heading); id ranges with a bare second half, missing ids, two prefixes,
  descending, more than 200 ids fail (golden-FALSE 200 ids and existing ranges); an IPv4 address and a
  `~` word fail (golden-FALSE `1.29.0`, `~40%`); id look-alikes fail; a prose word naming a tracked file
  fails; golden-FALSE possessive `CON-2002's`.
- F01-F19 (round 3): the round-2 reviewer's false refusals, each a golden-FALSE that must pass (`e.g.`,
  `i.e.`, `and/or`, `1,231`, `Node.js`, `v1.6.7-rc1`, `12:30`, `v1.6.7's`, `C++`, `3.5x`, `a -- b`,
  `1/2`, `ASP.NET`, `HTTP/2`, `TCP 1`, `top 3`, `tp1`).
- L1-L5b (round 3): the named limits, each pinned so a change of behaviour is seen: an upstream-path
  line range and a detached `:N` after an upstream-path pass unchecked; an unknown lower-case prefix
  passes; a row number in words passes; by design a TP look-alike, `e.g.` and `HTTP/2` inside a code span
  are refused.
- R5 (round 5, the structural tokenizer): RM2-RM14 one witness case per round-4 reviewer mutant;
  A1-A27 the round-4 attacks written as cases (ranges, sections with clauses, look-alikes with odd
  separators and suffixes, IPv4, `#N`, detached `:N`, all in prose and in code spans); one H case per
  folded confusable (Cyrillic and fullwidth letters) and H0, a golden-FALSE for a correct canonical id;
  GA, one golden-FALSE paragraph holding every admitted prose shape; G5, G8-G11 golden-FALSE controls
  (`C#`, `TCP/IP`, existing clauses, an existing range and section in code spans, a possessive id);
  Y20 a slash pair outside the closed word list fails. The anchor fixture's rule paragraph carries the
  clauses (A)(2), (A)(3), (B) and (E) the clause check reads, and the fork TSV fixture carries the
  `fix_commits` column.
- Q (round 6, fix of review round 5): Q1-Q11, Q15 and Q16 one witness case per round-5 reviewer
  code mutant CM1-CM12, CM15 and CM16; Q20-Q27 the look-alike and section classes (a repeated mark
  `CON__424242`, nine other mark runs, a `-N` suffix, `§11.4.66Z`, `§ 11.4.999`, `§11.4.66 (Z)`,
  `section 11.4.999`, a dotless tracked file `ZZNOTICE:99999`); golden-FALSE Q27b, Q30-Q35 (`F#`, `.NET`
  and closed words in spans, an id list, `12:30`, `v1.2.3.4` in spans); Q40 and Q41 pin the limits L9
  and L10. GA now also holds `F#` and `.NET`.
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
  or renderer mutant must make this suite fail; an equivalent mutant is replaced, never counted; it holds
  the author's sets, the round-2 reviewer's MD1-MD13 and MR7-MR11 verbatim, and a port for every reviewer
  needle the round-3 replacement removed; round 5 adds the round-4 reviewer's RM2-RM5, RM7, RM9, RM10,
  RM12-RM14 verbatim with ports for the absent needles, the author's round-5 set and one generated
  mutant per entry of each closed list the tokenizer and the prose grammar are built from; round 6 adds
  the round-5 reviewer's CM1-CM12, CM15 and CM16 verbatim and the author's round-6 set, and drops the
  author mutant `r3_span_lower_id_ok`, a duplicate of MD2p).
- RED and GREEN records: `docs/qa/third_party_register_2026_12_07/runs_structural/` and, for round 6,
  `runs_structural2/` (each names the suite and checker sha256 it was taken with).
