# `pi_frontmatter.py` — user guide

| Field | Value |
| --- | --- |
| Revision | 5 |
| Created | 2026-12-08 |
| Last modified | 2026-12-09T10:06:23Z |
| Status | active |

## Table of contents

- [Overview](#overview)
- [Prerequisites](#prerequisites)
- [The rule](#the-rule)
- [Who uses it](#who-uses-it)
- [Usage examples](#usage-examples)
- [Failure behaviour](#failure-behaviour)
- [What the writer guarantees](#what-the-writer-guarantees)
- [What it does not do](#what-it-does-not-do)
- [Tests](#tests)
- [Related scripts](#related-scripts)

## Overview

`scripts/testing/pi_frontmatter.py` is the one Python implementation of "where does pi's YAML
frontmatter start and end". The documentation tools that insert or read a §11.4.44 / §11.4.61
header must never put it inside a document's frontmatter, because pi's `parseFrontmatter` then
fails and pi drops the skill at load time (commit 318e1ec5 broke 7 skills that way). Before this
module, each tool kept its own copy of the boundary rule, and the copies drifted apart.

## Prerequisites

- `python3` (standard library only).
- No installation step: the tools load the file from the directory of their own real path.

## The rule

Read from pi 1.8.0 `dist/utils/frontmatter.js` (`extractFrontmatter`):

1. strip ONE leading BOM (U+FEFF); a second BOM stays, and the text then has no frontmatter;
2. turn `\r\n` and a bare `\r` into `\n`;
3. the text has frontmatter when it STARTS WITH `---` (so `----` and `--- x` open it);
4. it closes at the first later line that STARTS WITH `---` (`--- # end` and `----` close it);
   a line that starts with a BOM followed by `---` does not close it;
5. no closing line means no frontmatter at all.

Lines are split on `\n` only. Python's `str.splitlines()` also splits on U+2028, U+2029, U+0085,
form feed, vertical tab and FS/GS/RS; pi does not, so the module does not either.

The boundary functions (`split_lines`, `frontmatter_end`, ...) do not perform step 2 on their
input. `read_doc(path)` does: it reads the file's bytes and gives a text with `\r\n` and `\r`
turned into `\n`, which the tools then use. The bytes themselves are kept unchanged in the
snapshot, so the writer can put the file's own line ends back (see below).

The header window (`HEADER_WINDOW = 40`) is counted from the first line after the frontmatter.

## Who uses it

| Tool | How |
| --- | --- |
| `scripts/testing/backfill_md_metadata.py` | loads the module by path; reads with `read_doc`, writes with `write_guarded`; skips a file that is not valid UTF-8 |
| `scripts/testing/doc_header_scaffold.py` | loads the module by path; reads with `read_doc`, writes with `write_guarded` |
| `scripts/testing/doc_revision_bump.sh` | cannot import Python for the boundary; carries steps 1, 3, 4 and 5 in its marked `PI_FM_AWK` block and refuses any file with a CR not followed by a LF (`pi_bare_cr`) instead of implementing step 2; copies the document to a snapshot first, computes from the snapshot, and writes through `python3 pi_frontmatter.py --commit` |

Functions:

- `split_lines(text)`, `frontmatter_end(lines)` (0-based closing line, 0 when none),
  `body_start(lines)`, `header_window(lines, window=HEADER_WINDOW)`: the boundary rule;
- `corrupt_frontmatter(lines)`: a reason string when a `| Field | Value |` row, a
  `## Table of contents` heading (any case, any indentation), or a bold `**Revision:**` /
  `**Last modified:**` line or a `| Revision |` / `| Last modified |` row at column 0 already sits
  inside the frontmatter, including on the rest of the opener line after its first four characters
  (pi's frontmatter text starts there); `None` otherwise. Both Python tools refuse such a file
  (exit 3, `SKIP-CORRUPT-FRONTMATTER`) instead of adding a second header under the H1;
- `read_doc(path)`: a `Snapshot` of the file: `raw` (its bytes), `text` (decoded as UTF-8 with
  invalid bytes kept as surrogate escapes, line ends turned into `\n`), `undecodable` (true when
  the bytes are not valid UTF-8);
- `write_guarded(path, snap, new_text)`: the one write path of both Python tools. `snap` must be
  the `Snapshot` the tool read (a bare text is refused). It maps the change from `snap.text` to
  `new_text` back onto `snap.raw`: the unchanged prefix and suffix keep their exact bytes, and
  only the changed middle is encoded, with the file's own line end (when the file uses one kind
  of line end; `\n` when it mixes them) and with any invalid byte carried through. It refuses
  (`GuardError`) when those bytes would not read back as `new_text` (for example a merge of a
  bare CR and a LF), then hands the bytes to `commit_bytes`;
- `commit_bytes(path, old_raw, new_raw)`: refuses (`GuardError`, nothing written) when the
  frontmatter bytes (opener to closer, BOM included) or the boundary would change, or when the
  target is not writable; otherwise writes, see the next section. The command line form
  `python3 pi_frontmatter.py --commit TARGET SNAPSHOT NEW` does the same with two files of bytes
  (exit 0 written, 1 refused or failed with a reason on stderr, 2 usage).

## Usage examples

Diagnostic command line (prints the 0-based closing-line index, 0 when there is no frontmatter):

```bash
python3 scripts/testing/pi_frontmatter.py skills/constitution/SKILL.md
```

As a library, the tools load it by path so it also works under `python3 -I`:

```python
spec = importlib.util.spec_from_file_location("pi_frontmatter", path)
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
```

## Failure behaviour

Both Python tools stop with exit 2 and an `ERROR: shared frontmatter rule not loadable` line
when the file is missing, does not load (for example a `SyntaxError` or `NameError`), or lacks
the interface (`split_lines`, `frontmatter_end`, `body_start`, `header_window`,
`corrupt_frontmatter`, `read_doc`, `write_guarded`, the `GuardError` class, and a positive integer
`HEADER_WINDOW`, never `0`, a negative number or `True`). There is no fallback copy. The tools set
`sys.dont_write_bytecode` before loading it, so no `__pycache__` appears beside the source. A file of the same name planted beside a symlink to
a tool is not loaded: the tools use the directory of their real path.

## What the writer guarantees

Measured by `tests/testing/test_pi_frontmatter_writer.sh` on this host (Linux, ext4):

- outside the edited span, every byte is kept: CR LF line ends, invalid UTF-8 bytes, the BOM and
  the frontmatter bytes;
- the file is written at its real path (a symlink stays a symlink);
- just before it writes, the writer reads the file again and refuses (`GuardError`, nothing
  written) when it no longer equals the snapshot, so an edit made after the tool read the file
  is not reverted;
- a file with one link and owned by the user is replaced atomically by a temporary file in the
  same directory, but only when that temporary file's metadata is then EQUAL to the target's.
  The writer sets the group first (an unprivileged chown that changes the group clears
  set-group-ID), then removes every extended attribute the temporary file got when it was
  created and the target does not have (for example the access ACL a directory's default ACL
  gives every new file, which would otherwise add permissions to the document), copies every
  extended attribute the target has (ACLs are the `system.posix_acl_*` attributes), sets the
  mode with its set-user-ID, set-group-ID and sticky bits, and copies the user inode flags
  (`chattr`, for example `d` nodump). It then compares the two files: mode with special bits,
  owner, group, every extended attribute it can list (names in both directions and values), and
  the inode flags other than those the file system sets from layout (extents, inline data, huge
  file, an attribute inode, a directory index). Only when they are equal is the temporary file
  fsynced, renamed over the target, and the directory fsynced;
- a file with more than one hard link, a file owned by someone else, a case where no temporary
  file can be made beside it (for example a read-only directory), or a case where the metadata
  cannot be made equal is written in place (same inode, so the links, owner and attributes stay);
  the old bytes are put back when that write fails, then fsynced;
- no temporary file is left behind when a write fails or the metadata cannot be made equal.

What it does NOT guarantee (stated, not hidden):

- the re-read narrows the race with a concurrent writer but does not close it: an edit that
  lands between the last comparison and the rename (or the in-place write) is lost;
- the in-place path is not atomic against a crash: a crash during that write can leave a partly
  written file (the restore runs only when the write raises);
- the owner-other-than-the-user branch and the "file system does not support extended
  attributes" fallback are not exercised by the tests (they need root or another file system);
  their reviewer mutants (RV8, RV9) are recorded as not killable on this host;
- extended attributes this process cannot list (for example `trusted.*` for a user without
  `CAP_SYS_ADMIN`) are neither copied nor compared, so a replace can drop them; the writer cannot
  see that they exist. Inode flags a user cannot set (for example `i` immutable, `a`
  append-only) are compared, so the replace path cannot drop them; whether such a target is
  refused by the writability check or fails in the in-place write is UNCONFIRMED (setting those
  flags needs root, so no test makes such a file);
- the "metadata cannot be made equal" fallback is tested with conditions the test makes (an
  audit hook makes the temporary file's first `fsetxattr` fail, W39, or sets a stray extended
  attribute on it after the copy, W42), because on this host
  every property a user can give the target can also be given to the temporary file;
- a document in a read-only directory is written in place (not atomic, see above). Before this
  writer, `doc_revision_bump.sh` refused such a document; it now bumps it;
- `doc_revision_bump.sh` copies each document's bytes into `$TMPDIR` (mode 0600 files named
  `.doc_revision_bump.snap.*`, `.repl.*`, `.out.*`) and removes them in its EXIT trap; a run
  killed with SIGKILL leaves those copies in `$TMPDIR`, outside the repository.

## What it does not do

- It reads no file except through `read_doc` and the command line forms; it writes only through
  `write_guarded` / `commit_bytes`, and only the file a tool asks it to write.
- It does not parse YAML; it only finds the block boundary.

## Tests

`tests/testing/test_backfill_frontmatter.sh`:

- F30: a seeded corpus (hand cases plus 1200 generated inputs) against the module, the tools'
  functions and the bump's awk block, with a text-level oracle that is itself checked against
  pi's real parser (F30pi);
- F32: the same corpus through each tool's real read, write and command line, then the oracle
  and pi's real parser compare every file before and after;
- F27, F28, F33: the header-window boundary in the bump, the backfill and the scaffold;
- F31, F31b: no tool keeps a copy of the rule; the bump's one `"$PI_FM_AWK"` call site; every
  tool's `HEADER_WINDOW` equals the module's;
- F25k to F25n, F26g to F26n, F27i to F27m: corrupt frontmatter in both Python tools, the
  `--limit` and read-only cases, `--normalize` on the header line only, and the bump's bare CR at
  any line, CR LF, indentation, trailing text and read-only cases;
- F31c: a static check (Python AST) that the two Python tools write only through
  `write_guarded` and never edit by a search of the whole text;
- F34, F34b, F34c, F34d: the symlink-plant and broken-module loader cases, each module name the
  tools use removed in turn, bad `HEADER_WINDOW` values, and no `__pycache__` beside the source;
- F35: `write_guarded` itself (frontmatter change refused, read-only refused, atomic replace);
- F9: paired mutations, including the independent reviewers' mutants.

`tests/testing/test_pi_frontmatter_writer.sh` (the byte-exact writer, on real files): CR LF and
mixed line ends, valid multibyte UTF-8 before and after the edit (W34), invalid UTF-8, a
concurrent edit (made by an audit hook inside the real tool run, at the moment the tool opens
the file) including a same-length edit on both write paths (W35, W36), hard links, a shorter
in-place write (W37), symlinks, mode, set-group-ID with another group (W32), group, extended
attributes, ACLs, a directory default ACL (W31, and through the scaffold and the bump, T10), an
inode flag (W33), an inode flag the temporary file inherits from its directory and the
document lacks, which the flag copy must remove (W41), read-only files, a read-only directory
(W38), the metadata comparison function `_metadata()` on real files (W40; it does not exercise
the call that compares the temporary file with the target), the fallback when a metadata copy
raises (W39, the exception path) and when the copy completes but the comparison of the temporary
file with the target finds a difference (W42, the equality-check path), a write that fails with `EFBIG` (`ulimit -f`), the fsync calls
(counted with `strace`), the `--commit` command line, the bump run through a symlink (T11), and
each of the three tools run end to end. A library battery that stops early fails `WEND`. Its
paired mutants are in `tests/testing/test_pi_frontmatter_writer.mutants`; each row names the
checks that must catch it (`expect`), a kill counts only when one of them fails and only after an
unmutated copy (the identity control) passed every battery, and the mutants this host cannot
kill (RV8, RV9, RM7, RM8) are recorded with their reason (`equivalent`). A group check (W15,
W32, the W40 group case) is SKIP, with the reason, when no second group of the user can be given
to a file, as in a user namespace where an unmapped group shows as 65534 and `chown` to it fails
with `EINVAL`.

## Related scripts

- [backfill_md_metadata](backfill_md_metadata.md)
- [doc_header_scaffold](doc_header_scaffold.md)
- [doc_revision_bump](doc_revision_bump.md)
