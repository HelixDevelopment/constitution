# check_upstream_fork_register.py — Companion Guide

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-08T22:00:00Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [Usage examples](#usage-examples)
- [What is checked](#what-is-checked)
- [Exit codes](#exit-codes)
- [Edge cases and limits](#edge-cases-and-limits)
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
  `codegraph_patches.tsv`, `sources.tsv`), the item database `docs/workable_items.db` and a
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
5. TP tokens and item ids: a word starting with a `T`, `P` and a digit-like character (spacing,
   punctuation, a lower-case form, the letters O, I, l or `|` included) must be exactly `TP-<digits>`
   naming a row of `candidates.tsv`. Every other `ABC-123` token must be an item of the database or an
   old id of `id_mapping.tsv`. A lower-case token whose upper-case form starts with one of those prefixes
   (`tp-01`, `con-424242`) fails.
6. Prose words (default deny): outside code spans and the generated blocks, `&` and `@` fail, and every
   word must fully match a closed grammar: a plain or hyphenated word or a version (`round-1`, `v1.6.7`,
   `Apache-2.0`), a range `X..Y`, `#N`, `:N` or `:N-M`, `N%`, an ISO timestamp, a section number, an
   `--option`, a heading or list marker, or a table rule. Anything else (a path, URL, host name, file
   name, HTML character reference, symbol) fails and belongs in a code span.
   Citations: a code span word holding `://` or a path shape (`/`, `@`, `github.com`, a dot before a
   letter) is a citation (a span with spaces is a list of tokens) and must be a normalised repository path
   (tracked file, tracked directory ending `/`, or a glob; a line range `1 <= a <= b <= lines`),
   `github.com/OWNER/REPO` naming a known repository, or a name declared in
   `docs/third_party/external_names.tsv` (kinds `github-repo`, `npm-package`, `upstream-path`, `url`,
   `code-term`; a code-term is a printable source expression such as `process.env`, without `/`,
   attributed to a known upstream). Every declared name must be used.
7. Citation manifest: the sha256 of every cited file and line range; a missing entry, a changed hash, a
   duplicate and an unused entry fail.
8. SHA256SUMS: every tracked SHA256SUMS between a cited file and the repository root is verified by
   running `sha256sum --check --strict --quiet SHA256SUMS` in its directory (the tool and its version are
   printed). Its lines must be `<64 hex> <space or *><name>` (CRLF allowed; BSD tag lines and escaped
   names are refused); a name is mapped by realpath, so a name resolving outside its directory (a
   symlink included) fails; a cited file below a SHA256SUMS must be listed by one of them.
9. Bindings: each row's item description holds its rendered binding line exactly once, and no other
   line of any description names a register row: a line reading `register`, at most five non-word
   characters, `row`, at most eight, then `T`, `P` and a digit or look-alike (case ignored), so
   `Register-row: TP-01` and a binding line without the file name are both caught.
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
  github-repo names online). A link fragment into another file is not checked.
- A binding written in another word order (`Row TP-01 of the register`) is not recognised.
- Output written by the Python interpreter itself before the script starts (for example a syntax error
  in the script) does not pass through the sink.
- The redaction sink rewrites absolute paths by a character class; a path holding spaces is cut at the
  first space, and a secret placed in the last path segment (the basename) is printed. Keep secrets out
  of path names.
- The database is opened read-only (SQLite URI `mode=ro`, the path percent-encoded so `#`, `?` and `%`
  in a directory name cannot change the URI).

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
