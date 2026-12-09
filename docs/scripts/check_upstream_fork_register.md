# check_upstream_fork_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 8 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T12:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What is checked](#what-is-checked)
- [Exit codes](#exit-codes)
- [Edge cases and limits](#edge-cases-and-limits)
- [Changed claims (revision 6)](#changed-claims-revision-6)
- [Changed claims (revision 5)](#changed-claims-revision-5)
- [Related files](#related-files)

Source: `scripts/upstream_forks/check_upstream_fork_register.py`.

## Overview

Checks the third-party candidate register (`docs/third_party/upstream_fork_register.md`) and the machine
fork register (`docs/dependencies/upstream_forks.tsv`) so that neither can claim what the repository does
not hold. Since revision 5 (the structural replacement) it works by allow-list, not by recognising bad
shapes: the four generated blocks are rendered from tracked data by
`scripts/upstream_forks/render_register.py` and compared byte for byte, and everything outside them
must fit a closed grammar. The fork-register schema is read from the §11.4.305 anchor at run time; the
script carries no copy of the clause (F) vocabularies or row-field list.

## Prerequisites

- `python3` (standard library only), `git` and a `sha256sum` that supports `--check --strict` (GNU
  coreutils, or uutils coreutils as on the host where the evidence was recorded).
- The register, its citation manifest (`docs/third_party/upstream_fork_register.sha256`), the data files
  under `docs/third_party/` (`candidates.tsv`, `external_names.tsv`, `id_mapping.tsv`,
  `codegraph_patches.tsv`, `sources.tsv`, `tp_mentions.tsv`), the item database `docs/workable_items.db` and a
  `Constitution.md`. Until §11.4.305 lands on `main` the anchor part is BLIND; pass `--anchor` with a
  copy that has it to check that part too.
- Network access to github.com for the upstream probes, or `--offline`.

## Usage examples

```bash
# full check, anchor taken from this repository (BLIND while §11.4.305 is not on main)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py

# anchor from another checkout (read-only), offline
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --anchor /path/to/Constitution.md --offline

# after a deliberate evidence change: print the manifest the cited content needs (writes nothing)
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --offline --print-manifest

# after a data change: re-render the generated blocks, then check
python3 -I scripts/upstream_forks/render_register.py --write
python3 -I scripts/upstream_forks/check_upstream_fork_register.py --offline
```

Options: `--repo DIR`, `--db SQLITE`, `--anchor CONSTITUTION_MD`, `--offline`, `--timeout SECONDS`
(default 30), `--print-manifest`. Relative paths are taken from `--repo` (default: the git top level of
the current directory).

## What is checked

1. Controls first, each with a known answer: a path that exists and one that does not, an item that
   exists and one that does not, `sha256sum` accepting a right hash and refusing a wrong one, and (online)
   `git/git` answering and a fabricated repository not answering. A failed control gives BLIND.
2. Generated blocks: `register-table`, `bindings`, `tp05-patches` and `id-mapping`, each between its two
   fixed marker lines, must equal `render()` of the tracked data byte for byte. A block missing or
   present twice, an END without its BEGIN and any difference fail; a difference prints the first
   differing register line and at most 20 lines of diff.
3. Character set: every character is LF, printable ASCII (0x20 to 0x7E) or U+00A7, headings included.
4. Tables and markup: the only table outside the blocks is the metadata header directly under the H1,
   whose keys are a closed ordered list, each once. A `|` outside a code span, and `<` or `\` anywhere,
   fail outside the eight marker lines. Only inline links `[text](target)` are allowed; the target is a
   `#heading` of the register, a relative path to a tracked file, or a declared https URL.
5. TP tokens and item ids: in prose, a word starting with a `T`, `P` and a digit-like character
   (spacing, punctuation, a lower-case form, the letters O, I, l or `|` included) must be exactly
   `TP-<digits>` naming a row of `candidates.tsv`. In a code span the same holds for an upper-case `T`
   and `P`, and for a `t` or `p` of any case followed by `-` and a digit; code identifiers such as `tp1`,
   `tp.x1` and `tpl.Execute` are legal there. Every other `ABC-123` token, in prose and in code spans,
   must be an item of the database or an old id of `id_mapping.tsv`. An id look-alike is a known prefix,
   a separator and digits. With an upper-case prefix, any separator but `-` (any run of characters other
   than letters, digits and a line break, so `CON__424242`, `CON--424242`, `CON:424242`, `CON#424242`,
   `CON, 424242`, `CON_424242`, `CON 424242`, `CON.424242` and `CON - 424242`) fails in prose and in a
   code span. A lower-case or mixed-case prefix is a look-alike only when its separator holds no blank:
   in prose any such separator fails (`tp-01`, `con-424242`, `con.2`, `con:2`; `con: 2` is words); in a
   code span only `-` and `_` fail (`con-424242`, `tp_01`), and `con.424242`, `con:424242`,
   `con#424242`, `tp(1)` and `tp[0]` are code and pass (class A21). What follows the digits up to the
   next blank must be `'s` and closing marks, else the id is a look-alike (`CON-424242a`, `CON-2002.1`,
   `CON-2002_x`, `CON-2002-1`, `CON-2002:1`, `TP-01-5`). By design, a bare number joined to a canonical id
   by a connector (`CON-2002, 3 findings`, `CON-2002 and 2 others`) is read as a continued id and fails
   (L18).
   One claim tokenizer reads every free-text claim: section numbers with their clauses, id ranges, IPv4
   addresses, `#N`, detached `:N` and id look-alikes are one regular expression, applied identically to
   the prose of a line and to the content of each code span, after folding (NFKC one character at a time,
   then the Cyrillic and Greek look-alikes of `T`, `P`, `O`, `I` and `l`). Item descriptions are folded
   the same way before the TP binding check.
6. Prose words (default deny): on every line outside code spans and link targets, the lines of the
   generated blocks included, `&` and `@` fail, and every word must fully match a closed grammar: a plain
   or hyphenated word or a version of at most three parts (`round-1`, `v1.6.7`, `Apache-2.0`,
   `v1.6.7-rc1`), an id range `X..Y`, `#N`, `:N` or `:N-M`, `~N%`, an ISO timestamp, a clock time, a
   section number, an `--option`, a heading or list marker, a table rule, a number with thousands commas
   or a factor (`1,231`, `3.5x`), a fraction (`1/2`), `HTTP/<digit>`, an abbreviation of single letters
   (`e.g.`, `i.e.`), or one of the closed words `and/or`, `TCP/IP`, `I/O`, `read/write`, `input/output`,
   `client/server`, `Node.js`, `ASP.NET`, `C++`, `C#`, `F#`, `.NET`. A closed word written in a code span
   names no file and is not a citation. Each alternative and each closed word is one source
   line, proven by a generated mutant. Anything else (a path, URL, host
   name, IPv4 address, file name, HTML character reference, symbol, a `~` word) fails and belongs in a
   code span. A prose word with `.` or `/` that names a tracked file or a path segment of this repository
   fails: cite it in a code span.
   Free-text claims (closed grammar): an id range names two ids of one prefix, ascending, at most 200
   apart, every one existing; a detached `:N` or `:N-M` must follow, on the same line, a citation of one
   repository file and lie within its lines (after an upstream file it is accepted and not checked); a
   `#N` must be quoted (not followed by a digit, not preceded by a letter, a digit or `&`) in a file the
   register cites; a section number must name a heading of the anchor file (§11.4.305 itself excepted: its
   absence is the anchor BLIND), and each clause written after it (`(A)(2)`) must occur in the text of
   that section (for §11.4.305 only when its clause (F) was read); a range whose second id has no prefix
   (`TP-01..99`) and an IPv4 address fail.
   Citations: a code span word holding `://` or a path shape (`/`, `@`, `github.com`, a dot before a
   letter) is a citation (a span with spaces is a list of tokens). A name that is a path of this
   repository once any `:N`, `:N-M` or `#...` part is removed is always judged as that path: a tracked
   file, a tracked directory ending `/`, or a glob, with a line range `1 <= a <= b <= lines`, no range on a
   directory or an input file, and no `#` part. Otherwise it must be a declared code-term, a declared
   url, `github.com/OWNER/REPO` naming a known repository, `github.com/OWNER/REPO/<upstream-path>` for an
   upstream-path declared for that repository (the way to cite an upstream file named like a file of this
   repository), or a declared upstream-path or npm-package of `docs/third_party/external_names.tsv`. A
   code-term must match an allow-list grammar (identifiers joined by dots, an optional `()`, or the
   `tok:${hash12(entry.access)}` template form; never `/`, `:N`, `@` or `://`), must not be a tracked file
   or a path segment of this repository, and must name a known upstream. Every declared name must be used,
   and every npm-package, upstream-path, url and code-term must be quoted, with identifier boundaries, in
   a file the register cites.
7. Citation manifest: the sha256 of every cited file and line range; a missing entry, a changed hash, a
   duplicate and an unused entry fail.
8. SHA256SUMS: every tracked SHA256SUMS between a cited file and the repository root is verified by
   running `sha256sum --check --strict --quiet SHA256SUMS` in its directory (the tool and its version are
   printed). Its lines must be `<64 hex> <space or *><name>` (CRLF allowed; BSD tag lines and escaped
   names are refused); a name is mapped by realpath, so a name resolving outside its directory (a
   symlink included) fails; a cited file below a SHA256SUMS must be listed by one of them.
9. Bindings (default deny, whatever the word order): a TP token may appear in an item description
   only in the item of that row, which also holds its rendered binding line exactly once and names no
   other row, or in an item listed in `docs/third_party/tp_mentions.tsv` (tracked; columns `item` and
   `reason`; each item once, existing and not a row's item), which names existing rows as exactly
   `TP-<digits>` and holds no binding line. Every other item naming a row fails; today the list holds
   CON-2012, the register's delivery item.
10. Fork TSV against clause (F) of §11.4.305, read from `--anchor`: every row-field phrase maps to one
    column and every vocabulary value is in its closed set.
11. Upstreams (online only): every distinct GitHub repository is probed with an anonymous, read-only
    `git ls-remote --heads`; an empty answer is NOT-FOUND, a timeout gives BLIND.

Every line the checker writes, argparse usage and error messages, and the traceback of an uncaught
exception, go through one sink
(`render_register.redact`): the checkout root becomes `.` (a path under it becomes repository-relative),
the home directory becomes `<HOME>`, and any other absolute path becomes `<abs>/<basename>`.

## Exit codes

| Code | Verdict | Meaning |
| --- | --- | --- |
| 0 | PASS | every check passed, upstream probes included |
| 1 | FAIL | at least one check failed |
| 2 | BLIND | a control failed, a source cannot be read, the anchor is absent or unparseable (every other check passing), a probe or the SUMS tool timed out, or an internal error |
| 3 | PASS-OFFLINE | every local check passed; upstream reachability was not checked |
| 64 | usage | bad or removed arguments |

`--print-manifest` exits 0 after printing (or 2 when a control fails); it is not a check.

## Edge cases and limits

- It proves that cited content has not changed since the manifest was recorded and that the generated
  blocks equal their data; it does not prove that a cited line says what the prose claims. That stays a
  review task.
- The manifest is written by a person after review (`--print-manifest` output). A cited file outside
  every SHA256SUMS can be rewritten together with its manifest line; review of the manifest diff is the
  guard.
- An external name (a code-term included) is declared, not verified against its upstream (except
  github-repo names online); that it is quoted in a cited file proves only that the name occurs there. A
  link fragment into another file is not checked. A code span word without a path shape (`runStdio`,
  `EOF`) is not a citation and is not checked.
- Named limits, each pinned by a test (L1-L8): an upstream-path's line range and a detached `:N` after
  an upstream-path are not checked (L1, L1b); an id with an unknown lower-case prefix (`zzq-424242`)
  passes (L2); a row number spelled out in words passes (L3); an id look-alike with no separator
  (`CON424242`) passes (L6); a clause is checked by the literal presence of `(X)` in its section's text,
  so `(A)(2)` is not proven to be clause (2) of clause (A) (L7); only the listed confusables are folded
  (L8). By design, a TP look-alike inside a code span is refused (L4), and `e.g.` and `HTTP/2` written
  inside a code span are refused (L5, L5b): write them in prose, where they are legal. A detached number
  written as `.:N` or `::N` is not read, so `::1` stays a literal (L10). L11: a line number written in
  words after a citation (`line 5`) is not read. L12: an id whose prefix is spelled with separators
  inside it (`C-O-N-5`) is not read. L13: a section or id list continued across a line break after its
  connector is not read; a section word (`section`, `sec.`, `§§`) or an upper-case id prefix that ends
  one line is joined to a number that starts the next (not when that line is a list item, `- 3`). L14 (by
  design): a bare dotted number of three or more parts of one of the anchor's heading families
  (`11.4.N`) is a section claim; write a version of that shape with `v`; a two-part number (`12.5 GB`,
  `12.30`, `node>=12.22`) is an ordinary number. L15 (by design): an upper-case id prefix followed by
  punctuation and digits (`TP: 9`) is a look-alike. L16: a gap of two or more words (`§N(B) and then
  (Z)`) or of one word with a capital (`§11.4.305 Terms, (C)(2)`, a heading's name) ends a clause run, and so does a sentence end in prose (`(B). (Z)`, `(B)! (Z)`: the mark glued to the
  run, then a blank); the group after it is not read. L17: an abbreviated
  section number (`§11.4.107(10)/.112`) is not read. L18 (by design): see the id rule above.
- Clause lists (L9, closed in round 3 of the structural item): every clause run after a section number,
  and every section number of a list, is read with ONE connector set, `LIST_CONNECTORS` (`,` `-` `;` `:`
  `/` `|` `&` `+` `..` and the words `and`, `or`, `to`, `through`, `plus`), the same in prose and in code
  spans, inside one parenthesis (`(B, C)`), between parentheses (`(B) to (F)`) and between numbers
  (`§11.4.66; 11.4.67`). A clause label may be dotted (`§11.4.230(E.4)`). A run that cannot be read
  fails, and so does a label-like group reached through any other mark (`§N(B) ~ (Z)`, `§N: (Z)`, a stray
  bracket `§N(B) ( (Z)`, and in a code span also `.`, `!` and `?`) or through one lower-case word
  (`§N(B) versus (Z)`, `§N until (Z)`); connector words are read in any case (`AND`, `To`); a group written
  apart (`§N (Z)`, `§N, clause (Z1Z9)`) fails; a glued mark that is no connector, then a digit, runs into
  the number (`§11.4.66'11.4.999`). The connector set is the class inventory of
  `docs/qa/third_party_register_2026_12_07/tools/connector_inventory.py` run on the real anchor and the
  register; the class probes (every printable ASCII mark, glued and spaced, and a word list, in prose and in
  code spans) are in `docs/qa/third_party_register_2026_12_07/runs_structural4/`.
- Section numbers (round 6, round 3 of the structural item): `section N.N` (any case, joined to its number
  by blanks or by `-`, `:` or `_`: `section-11.4.999`, `section:11.4.999`) is read and checked like `§N.N`
  (not after a hyphen: `cross-section 4.9` is a word); a section sign
  not followed directly by a number fails; a section number running into a letter, a digit, `_` or `%`
  (`§11.4.66Z`, `11.4.999b`, `11.4.999%`) is read as a claim and fails; a clause written apart from its number (`§11.4.66 (Z)`) fails: write `§N(X)`.
- A tracked file without a dot in its name (`LICENSE`, `NOTICE`) is a citation when written in a code
  span, so `LICENSE:99999` is checked against its line count.
- The fork TSV maps `fix_commits` to the anchor phrase "fix commits"; an anchor text without that phrase
  (an earlier §11.4.305 draft) fails the mapping. The TSV follows the anchor it lands with.
- Output written by the Python interpreter itself before the script starts (for example a syntax error
  in the script) does not pass through the sink.
- The redaction sink rewrites absolute paths by a character class; a path holding spaces is cut at the
  first space, and a secret placed in the last path segment (the basename) is printed. Keep secrets out
  of path names.
- The database is opened read-only (SQLite URI `mode=ro`, the path percent-encoded so `#`, `?` and `%`
  in a directory name cannot change the URI).

## Changed claims (revision 8)

- The look-alike separator is one class, any run of non-alphanumeric characters other than a line
  break, so a repeated or unusual mark (`CON__424242`, `CON::424242`, `CON,424242`) fails; a suffix of
  `-` and a number (`CON-2002-1`) fails.
- `section N.N` is read as a section number; a bare section sign, a number running into a letter and a
  clause written apart from its number fail.
- A tracked dotless file in a code span is a citation (`LICENSE:99999` fails).
- New legal prose words: `F#`, `.NET`; closed words are legal in code spans.
- Named limits L9 and L10 added (see Limits).

## Changed claims (revision 7)

- One claim tokenizer replaces the separate look-alike, detached `:N`, range, `#N` and section readers;
  it runs on code spans as well as prose, so `§11.4.999`, `#999999`, `10.9.8.7`, `TP-01..99` and
  `` `file :99999` `` inside a code span now fail.
- Look-alikes with `.`, `'`, a spaced `-`, or a `.N` or `_x` suffix fail (`CON.424242`, `CON'424242`,
  `CON - 424242`, `CON-2002.1`, `CON-2002_x`).
- Clauses after a section number are checked against the text of that section.
- Item descriptions are folded (NFKC and Cyrillic or Greek look-alikes) before the binding check.
- New legal prose words: `TCP/IP`, `I/O`, `read/write`, `input/output`, `client/server`, `C#`.
- The fork TSV gains the column `fix_commits` (anchor phrase "fix commits").

## Changed claims (revision 6)

- A code-term is no longer any printable expression: it must match the identifier allow-list, and one
  equal to a tracked file or a path segment of this repository is refused. A citation that is a path of
  this repository (after removing `:N`, `:N-M` or `#...`) is always judged as that path, even when the
  same name is declared as an external name; a `#` part on such a path fails.
- An upstream-path may now equal a file of this repository; it is cited as
  `github.com/OWNER/REPO/<path>`, and its bare form keeps meaning the repository file.
- The binding check is a default deny over every item description, read through
  `docs/third_party/tp_mentions.tsv`, instead of a recogniser of one word order.
- New checks: TP and item ids in code spans, id look-alikes, id ranges, detached `:N`, `#N`, section
  numbers, prose words naming repository files, and the quoting of every declared npm-package,
  upstream-path, url and code-term in a cited file.
- New legal prose spellings: `e.g.`, `i.e.`, `and/or`, `1,231`, `Node.js`, `v1.6.7-rc1`, `12:30`,
  `v1.6.7's`, `C++`, `3.5x`, `1/2`, `ASP.NET`, `HTTP/2`; a version has at most three parts, so an IPv4
  address is refused; `~` is no longer stripped from a word.

## Changed claims (revision 5)

- The options `--register`, `--tsv` and `--manifest` were removed; passing one is a usage error (exit 64).
- The register's licence-sources and fork-pin metadata rows are gone: licence sources live in
  `docs/third_party/sources.tsv`, the pin count is part of the rendered `register-table` block, and
  `tp05_patches.tsv` was renamed `codegraph_patches.tsv`.
- `<` and `\` are refused in the whole document (outside marker lines), not only in tables.
- A source that cannot be read (an OS or database error) is BLIND, never FAIL.
- `key=/abs/path` and `key:/abs/path` forms are now redacted by the sink.

## Related files

- Renderer: `scripts/upstream_forks/render_register.py` ([guide](render_register.md))
- Test suite: `scripts/upstream_forks/tests/test_check_upstream_fork_register.py`, run by
  `scripts/upstream_forks/tests/test_check_upstream_fork_register.sh` ([guide](test_check_upstream_fork_register.md))
- Test entry: `scripts/upstream_forks/tests/fixtures/checker_test_entry.py` ([guide](checker_test_entry.md))
- Real-register test: `scripts/upstream_forks/tests/test_real_upstream_fork_register.sh` ([guide](test_real_upstream_fork_register.md))
- Row judged by the full-suite runner: `scripts/upstream_forks/tests/test_real_row_judged.sh` ([guide](test_real_row_judged.md))
- Paired mutation evidence: `docs/qa/third_party_register_2026_12_07/runs_structural/`
- Register: `docs/third_party/upstream_fork_register.md`; TSV: `docs/dependencies/upstream_forks.tsv`
